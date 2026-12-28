"""The Playroom's missing piece (MP1): the marble run's lost wheel, the gap it left, and the flap where the balls come out.

All of it is the marble run's own tin, wood and brass (../playthings/build_playthings.py), and what belongs together is of
one yellow: the lost wheel, the mouth of the chute under the gap, the pipe the balls come down by and the flap at its end.
  elbow      the wheel with its bent run, as marble_turn: origin on its axle, unturned it joins its TOP and its RIGHT.
  gap        what is left where it sat: the empty socket with its bare axle, and the chute's mouth under it. Origin as the
             wheel's; the board's front is 0.06 behind it.
  flap       on a wall: the pipe, the box the balls come out of, and the tray. Feet at z 0, the wall at y 0.
  flap_door  the flap itself, hanging from its hinge (the origin; HINGE in client/dangers/track_gap_view.gd).
Front at -Y here (the game's +z). Nothing has a word on it.
Out: godot/assets/props/missing_piece/. Run from the checkout root (Blender 5.3):

  blender --background --factory-startup --python-exit-code 1 --python assets_src/blender/missing_piece/build_missing_piece.py \
      -- [--only a,b] [--draft] [--shots DIR]
"""
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "playthings"))
from build_playthings import PI, R, T, Piece, disc, done, kit, run, shape, star  # noqa: E402

# The one yellow, brighter than the toys' own: it has to be told across a room of faded colours.
kit.PAINTS["sun"] = ("#ffc81e", 0.05, 0.30, "#d8a83a", 0.25)

OUT = os.path.join(HERE, "..", "..", "..", "godot", "assets", "props", "missing_piece")
RAD = 0.13


def bent_run(p, paint, y=0.0):
    """marble_turn's channel: a floor and two lips, from the top to the right."""
    n = 10
    for q, w, h in ((RAD, 0.034, 0.012), (RAD - 0.021, 0.009, 0.030), (RAD + 0.021, 0.009, 0.030)):
        secs = []
        for i in range(n + 1):
            a = PI / 2 * i / n
            (x0, z0), (x1, z1) = [(RAD - k * math.cos(a), RAD - k * math.sin(a)) for k in (q - w / 2, q + w / 2)]
            secs.append([(x0, y, z0), (x1, y, z1), (x1, y - h, z1), (x0, y - h, z0)])
        p.loft(secs, paint, False)


def elbow():
    p = Piece("elbow")
    p.lathe([(0.050, -0.060), (0.118, -0.060), (RAD, -0.050), (RAD, -0.010), (0.122, 0.0), (0.0, 0.0)], "sun", 32, R(90, "X"), True)
    p.lathe([(0.104, 0.0), (0.104, 0.003), (0.0, 0.003)], "tin_cream", 28, R(90, "X"), False, False)
    bent_run(p, "track")
    for a in (180, 225, 270):
        x, z = 0.095 * math.cos(math.radians(a)), 0.095 * math.sin(math.radians(a))
        p.lathe([(0.012, 0.0), (0.012, 0.018), (0.008, 0.024), (0.0, 0.025)], "wood", 10, T(x, 0, z) @ R(90, "X"), True, False)
    p.lathe([(0.016, 0.0), (0.014, 0.008), (0.0, 0.010)], "brass", 12, T(-0.020, 0, -0.020) @ R(90, "X"), True, False)
    return done(p)


def gap():
    p = Piece("gap")
    b = 0.060   # the board's front
    # The socket: black in a yellow rim, the bare square axle in the middle with its pin still through it.
    p.lathe([(0.128, 0.0), (0.128, 0.004), (0.0, 0.004)], "inside", 32, T(0, b, 0) @ R(90, "X"), False, False)
    p.ring((0, b - 0.006, 0), (0, 1, 0), 0.142, 0.019, "sun", 32, 8)
    p.box((0, b - 0.024, 0), (0.026, 0.048, 0.026), "brass", 0.003)
    p.tube([(-0.026, b - 0.038, 0.0), (0.026, b - 0.038, 0.0)], 0.004, "brass", 8)
    for a in (35, 155, 275):
        x, z = 0.095 * math.cos(math.radians(a)), 0.095 * math.sin(math.radians(a))
        p.lathe([(0.010, 0.004), (0.010, 0.010), (0.0, 0.012)], "brass", 10, T(x, b, z) @ R(90, "X"), True, False)
    # The chute's mouth under it: half a funnel against the board, black inside, going in at its foot.
    k = 14
    secs = []
    for rx, ry, z in ((0.150, 0.120, -0.165), (0.144, 0.114, -0.172), (0.085, 0.080, -0.250), (0.060, 0.060, -0.330)):
        secs.append([(rx * math.cos(PI * i / k), b - ry * math.sin(PI * i / k), z) for i in range(k + 1)])
    v = [q for s in secs for q in s]
    n = k + 1
    p.add(v, [(i + j * n, i + 1 + j * n, i + 1 + (j + 1) * n, i + (j + 1) * n) for j in range(3) for i in range(k)], "sun", True)
    inner = [(x * 0.93, b + (y - b) * 0.93, z) for x, y, z in v]
    p.add(inner, [(i + (j + 1) * n, i + 1 + (j + 1) * n, i + 1 + j * n, i + j * n) for j in range(3) for i in range(k)], "inside", True)
    p.add(secs[0] + [(x * 0.93, b + (y - b) * 0.93, z) for x, y, z in secs[0]], [(i + n, i + 1 + n, i + 1, i) for i in range(k)], "sun", False)
    return done(p)


def flap():
    p = Piece("flap")
    # The pipe comes out of the wall high up, bends, and stands down into the box. Bands of brass hold it.
    bend = [(0.0, -0.110 * math.sin(PI / 2 * i / 6) - 0.002, 2.170 - 0.110 + 0.110 * math.cos(PI / 2 * i / 6)) for i in range(7)]
    p.tube([(0.0, 0.0, 2.170)] + bend[1:] + [(0.0, -0.112, 1.480)], 0.072, "sun", 18)
    p.lathe([(0.072, 0.0), (0.112, 0.0), (0.112, 0.014), (0.072, 0.018)], "brass", 20, T(0, 0, 2.170) @ R(90, "X"), True, False)
    for z in (1.98, 1.72):
        p.ring((0, -0.112, z), (0, 0, 1), 0.074, 0.009, "brass", 20, 6)
        p.box((0, -0.020, z), (0.040, 0.040, 0.022), "brass", 0.003)
    # The box: a wooden frame with a tin roof round a black mouth; a painted star over the mouth.
    p.box((0, -0.012, 1.240), (0.460, 0.024, 0.520), "night", 0.006, 1)
    for s in (-1, 1):
        p.box((s * 0.215, -0.110, 1.240), (0.040, 0.200, 0.500), "wood", 0.008, 2)
    p.box((0, -0.115, 1.475), (0.500, 0.230, 0.036), "tin_red", 0.008, 2)
    p.box((0, -0.196, 1.405), (0.392, 0.020, 0.110), "tin_blue", 0.004, 1)
    shape(p, star(0.040, 0.42), (0.0, -0.2075, 1.405), "sun", 0.004)
    p.slab((-0.196, -0.190, 1.080), (0.196, -0.026, 1.092), "tin_green")
    # (The backs stand 7 cm off the wall: a deck's netting hangs 5 cm off it.)
    p.slab((-0.196, -0.076, 1.080), (0.196, -0.070, 1.460), "inside")
    # The tray under it, deep enough for the wheel, its lip the flap's yellow.
    for s in (-1, 1):
        p.box((s * 0.215, -0.120, 0.880), (0.040, 0.220, 0.240), "wood", 0.008, 2)
    p.slab((-0.215, -0.076, 0.765), (0.215, 0.0, 1.082), "night", 0.004)
    p.slab((-0.215, -0.235, 0.765), (0.215, 0.0, 0.785), "tin_green", 0.003)
    p.box((0, -0.234, 0.800), (0.470, 0.020, 0.074), "sun", 0.006, 2)
    return done(p)


def flap_door():
    p = Piece("flap_door")
    p.box((0, -0.006, -0.128), (0.376, 0.014, 0.236), "sun", 0.005, 2)
    p.box((0, -0.015, -0.128), (0.300, 0.006, 0.164), "tin_blue", 0.003, 1)
    shape(p, disc(0.052, 20), (0.0, -0.020, -0.128), "sun", 0.004)
    p.tube([(-0.192, 0.0, 0.0), (0.192, 0.0, 0.0)], 0.009, "brass", 10)
    p.box((0, -0.022, -0.236), (0.090, 0.030, 0.018), "brass", 0.004, 1)
    return done(p)


PIECES = {"elbow": (elbow, 256), "gap": (gap, 256), "flap": (flap, 512), "flap_door": (flap_door, 256)}

if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    run(PIECES, OUT)
