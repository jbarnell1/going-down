"""The Reactor's four, the second and third time (floors 14 and 21), from the players' own figure crewmate.glb.

    blender -b --factory-startup -t 4 --python-exit-code 1 --python build_crew.py

Out: godot/assets/entities/worn/crew_worn.glb (the skeleton and the meshes worn_<state><seat>: worn_21 to worn_24 and
worn_31 to worn_34) and crew_<state>_<seat>.webp (the suit, stained and split, with what is gone cut out of it).
Second: the suit has split; one sleeve, one trouser leg and a flank are gone, and what is in it is wrapped in strips.
Third: nothing is left between the belt and the chest but a wrapped pole, both sleeves are gone, the head is bound and
its cables hang down the back. The number and the screen stay clear of all of it.
The floor has no triangle to spare: a figure's new parts may be no more than the triangles that its holes take away
(client/worn_figure.gd `trimmed`), so everything here is as plain as it can be.
"""
import sys
from math import cos, pi, sin
from pathlib import Path

import bpy
import numpy as np
from mathutils import Vector

sys.path.insert(0, str(Path(__file__).resolve().parent))
import kit
from kit import Grow, Rng, noise, step

SRC = kit.REPO / "godot/assets/entities/crewmate.glb"
OUT = kit.REPO / "godot/assets/entities/worn"
SIZE = 256
WRAP = (.585, .51, .395)
WRAP_DARK = (.35, .295, .225)
CLOTH = (.52, .51, .47)
CABLE = (.10, .10, .095)
SIDE = {"Left": 1, "Right": -1}
# Which side of each seat has gone first: sleeve, leg, flank.
SEATS = {1: ("Left", "Right", "Left"), 2: ("Right", "Left", "Right"), 3: ("Left", "Left", "Right"), 4: ("Right", "Right", "Left")}


# ---------------------------------------------------------------- the suit

def hole(p, seat, how):
    """How far inside a part that is gone, in metres (over 0: gone)."""
    x, y, z = p.T
    arm, leg, flank = (SIDE[s] for s in SEATS[seat])
    rag = (noise(p, .055, 30 + seat) - .5) * .07
    out = np.full(len(p), -1.0)

    def add(d, where):
        nonlocal out
        out = np.where(where, np.maximum(out, d), out)

    arms = (np.abs(x) > .19) & (z > 1.25)
    for side in ((arm,) if how == 2 else (arm, -arm)):
        first = side == arm
        a = .39 if first and how == 3 else .45
        add(x * side - a + rag, arms & (x * side > 0))
    legs = z < .60
    for side in ((leg,) if how == 2 else (leg,)):
        add((.43 if how == 2 else .48) - z + rag, legs & (x * side > 0))
    trunk = (np.abs(x) < .19) & (z > .88) & (z < 1.5)
    if how == 2:
        # A gash from under the arm to the belt, round the flank to the front and the back.
        d = np.minimum(np.minimum(z - 1.045, 1.30 - z), x * flank - .085 - .35 * np.maximum(0, z - 1.2))
        add(d + rag * .7, trunk)
    else:
        add(np.minimum(z - .945, 1.165 - z) + rag * .5, trunk)
    return out


def suit(body, seat, how):
    can = kit.Canvas(body, 0, SIZE)
    p, n, c, alpha, bone = can.get()
    x, y, z = p.T
    # The first visit's drained, darkened cloth (station_crew_view.gd bloodied_suit), older: brown where it was red.
    g = c.mean(1, keepdims=True)
    c = (c * .65 + g * .35) * (.79 if how == 2 else .84)
    stain = noise(p, (.10, .10, .15), 60 + seat) * .7 + noise(p, .035, 70 + seat) * .3
    soak = step(.57, .74, stain)
    c += (np.array([.19, .105, .07]) - c) * (.80 * soak)[:, None]
    ring = step(.50, .56, stain) * step(.64, .57, stain)
    c += (np.array([.33, .24, .15]) - c) * (.30 * ring)[:, None]
    grime = step(.55, .10, z) * (.5 + .5 * noise(p, .06, 80 + seat))
    c *= (1 - .35 * grime)[:, None]
    h = hole(p, seat, how)
    edge = step(-.030, -.004, h) * (h < 0)
    c *= (1 - .45 * edge)[:, None]
    kit.save_webp(can.put(c, np.where(h > 0, 0.0, 1.0)), OUT / f"crew_{how}_{seat}.webp")


# ---------------------------------------------------------------- what is in it

def bound(g, path, radii, bone, rng, sides=4, flat=1.0):
    """A limb bound in strips: each ring a little wider or narrower than the last, pale and dark by turns."""
    k = rng(0, 5)
    n = len(path)
    tones = []
    for i in range(n):
        m = .10 if i % 2 else .62
        m = min(1, max(0, m + .22 * sin(i * 2.3 + k)))
        tones.append(tuple(a * (1 - m) + b * m for a, b in zip(WRAP, WRAP_DARK)))
    g.tube(path, [r * (1.10 if i % 2 else .90) for i, r in enumerate(radii)], tones, bone, sides=sides, flat=flat, tip=False, start=False, end=False)


def line(a, b, n, r0, r1):
    a, b = Vector(a), Vector(b)
    return [a.lerp(b, i / n) for i in range(n + 1)], [r0 + (r1 - r0) * i / n for i in range(n + 1)]


def strip(g, rng, at, end, width, side, bone, tone=CLOTH, bow=(0, 0, 0)):
    """A loose flap: two faces, one bend."""
    at, end, bow = Vector(at), Vector(end), Vector(bow)
    mid = at.lerp(end, .55) + bow
    d = (end - at).normalized()
    s = Vector(side)
    s = (s - d * s.dot(d)).normalized() * width / 2
    k = rng(.8, 1.15)
    col = [tuple(c * k * m for c in tone) for m in (.85, 1.05, .62)]
    w = g.weigh(bone, at)
    for flip in (1, -1):
        off = s.cross(d).normalized() * .003 * flip
        a, b, c, e = (g.add(at - s + off, col[0], w), g.add(at + s + off, col[0], w), g.add(mid + s * .8 + off, col[1], w), g.add(mid - s * .9 + off, col[1], w))
        f = g.add(end + s * rng(-.6, .6) + off, col[2], w)
        for face in ((a, b, c, e), (e, c, f)):
            g.f.append(face if flip > 0 else tuple(reversed(face)))


def fore(g, rng, side, thin):
    """The arm from the elbow to the glove."""
    s = SIDE[side]
    start = .37 if thin else .43
    path, rad = line((s * start, 0, 1.40), (s * .72, 0, 1.40), 4, .042 if not thin else .036, .030 if not thin else .024)
    bound(g, path, rad, None, rng)
    fall = f"{side}ForeArm"
    strip(g, rng, (s * .47, .02, 1.375), (s * rng(.66, .74), .03, 1.24 - rng(0, .05)), .06, (0, 1, 0), fall, WRAP)
    strip(g, rng, (s * .44, -.035, 1.42), (s * rng(.56, .62), -.10, 1.30), .055, (0, 0, 1), fall)
    return g


def shin(g, rng, side, high):
    s = SIDE[side]
    path, rad = line((s * .112, -.012, high), (s * .12, .012, .06), 4, .054, .038)
    bound(g, path, rad, None, rng)
    strip(g, rng, (s * .175, 0, high - .03), (s * .20, .03, high - rng(.22, .28)), .07, (0, 1, 0), f"{side}Leg")
    strip(g, rng, (s * .11, .065, high - .02), (s * .10, .12, high - rng(.16, .24)), .07, (1, 0, 0), f"{side}Leg")


def cables(g, rng, k):
    """From the back of the screen down to the back of the chest."""
    for i in range(k):
        x = (-.055, .05, .0)[i]
        a, b = Vector((x * 1.4, .03, 1.60)), Vector((x * .8 + .02, .075, 1.445 - .02 * i))
        pts = [a, (a + b) / 2 + Vector((0, .15, .03 - .03 * i)), b]

        def weigh(p, top=1.60, low=1.40):
            t = min(1, max(0, (p[2] - low) / (top - low)))
            return {"Head": t, "Spine2": 1 - t}
        g.tube(pts, [.014] * 3, CABLE, weigh, sides=3, tip=False, start=False, end=False)


def second(body, seat):
    rng = Rng(140 + seat)
    g = Grow(body)
    arm, leg, flank = SEATS[seat]
    f = SIDE[flank]
    fore(g, rng, arm, False)
    shin(g, rng, leg, .48)
    # The trunk seen through the gash, bound, well inside the suit.
    bound(g, *line((f * .055, -.012, 1.0), (f * .045, -.012, 1.31), 3, .098, .108), None, rng, sides=5, flat=.66)
    # The suit's side hangs from the belt and the armpit.
    strip(g, rng, (f * .165, -.04, 1.06), (f * rng(.25, .29), -.07, .84), .11, (0, 1, 0), "Hips", bow=(f * .035, 0, 0))
    strip(g, rng, (f * .15, .06, 1.05), (f * rng(.21, .25), .12, .80), .10, (.5, 1, 0), "Hips", bow=(f * .02, .02, 0))
    cables(g, rng, 1)
    return g


def third(body, seat):
    rng = Rng(210 + seat)
    g = Grow(body)
    arm, leg, flank = SEATS[seat]
    other = "Right" if arm == "Left" else "Left"
    f = SIDE[flank]
    fore(g, rng, arm, True)
    fore(g, rng, other, False)
    shin(g, rng, leg, .52)
    # A pole for a waist: it closes the trousers below and the chest above.
    path = [(0, .012, .90), (0, .012, .955), (.008 * f, .020, .995), (-.006 * f, .022, 1.05), (.006 * f, .018, 1.10), (0, -.002, 1.145), (0, -.012, 1.185)]
    bound(g, path, [.175, .130, .068, .058, .066, .125, .150], None, rng, sides=5, flat=.60)
    # What is left of the jacket hangs round it from the chest.
    for a, l, w in ((.2, .33, .12), (1.45, .24, .13), (2.8, .36, .12), (4.1, .09, .11), (5.3, .13, .10)):
        a += rng(-.2, .2)
        at = Vector((cos(a) * .160, sin(a) * .095, 1.185))
        out = Vector((cos(a), sin(a), 0))
        strip(g, rng, at, at + out * rng(.05, .10) - Vector((0, 0, l * rng(.9, 1.15))), w, (-sin(a), cos(a), 0), "Spine1", bow=out * .03)
    # The head bound over the crown and under the back of the skull, one end loose; the screen in front is clear.
    pts = [Vector((cos(a) * .106, .028 + sin(a) * .098, 1.69 + .03 * sin(a * 2 + f))) for a in [pi * (-.02 + 1.04 * i / 5) for i in range(6)]]
    g.tube(pts, [.032, .040, .034, .042, .034, .032], [tuple(c * (1.0 if i % 2 else .70) for c in WRAP) for i in range(6)], "Head", sides=3, tip=False, start=False, end=False)
    strip(g, rng, (.085 * f, .09, 1.66), (.19 * f, .15, 1.39), .05, (1, 0, 0), "Head", WRAP, bow=(.03 * f, .03, 0))
    cables(g, rng, 3)
    return g


def main():
    rig = kit.load(SRC)
    body = bpy.data.objects["Crewmate_body"]
    OUT.mkdir(parents=True, exist_ok=True)
    made = []
    for how, make in ((2, second), (3, third)):
        for seat in SEATS:
            suit(body, seat, how)
            g = make(body, seat)
            made.append(g.build(f"worn_{how}{seat}", rig))
            print(f"worn_{how}{seat}: {g.tris()} triangles, {len(g.v)} corners")
    kit.export(made, rig, OUT / "crew_worn.glb")


main()
