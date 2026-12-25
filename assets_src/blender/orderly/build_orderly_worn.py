"""The Orderly's two worn states (look only; drawn by godot/client/orderly_view.gd on the second and third visit).

From godot/assets/entities/orderly_v2.glb, which is only read, this builds
  godot/assets/entities/orderly_worn.glb          the meshes Worn2 and Worn3, bound to the same bones, no clips
  godot/assets/entities/orderly_worn_body2.webp   the figure's own texture worn, holes where the gown is gone (and _body3)
  godot/assets/entities/orderly_worn_parts.webp   the added parts' picture

State 2: the right half of the gown hangs in strips and the bed-tube hoops it was hung on show; the paper mask is torn,
half of its print gone, the wound gauze behind it soaked with the old ink. State 3: the gown is a collar and a few
strips on a whole cage of bent tubes with springs in it, a bent drip pole stands over one shoulder, the cap is gone, and
one torn piece of the mask hangs from a wire face over the gauze.

  tools/blender/blender-5.3.0-windows-x64/blender.exe --background --factory-startup -t 4 --python-exit-code 1 \\
      --python assets_src/blender/orderly/build_orderly_worn.py
"""
import math
import os
import sys

import numpy as np

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "worn"))
import kit  # noqa: E402
from kit import ENT, Body, Parts, mix, noise, rough, step  # noqa: E402

import bpy  # noqa: E402

SIZE = 512
GAUZE = np.array([0.56, 0.52, 0.43])
GAUZE_DARK = np.array([0.33, 0.27, 0.21])
PAPER = np.array([0.80, 0.80, 0.70])
INK = np.array([0.09, 0.09, 0.10])
HEAD = np.array([-0.005, -0.235, 2.56])     # the axis the head's coverings go round

# The parts' picture, patches [u0, v0, u1, v1] with v from the bottom.
P_MASK2 = (0.0, 0.5, 0.5, 1.0)
P_MASK3 = (0.5, 0.5, 1.0, 1.0)
P_CORE = (0.0, 0.0, 0.5, 0.5)
P_TUBE = (0.5, 0.375, 0.625, 0.5)
P_WIRE = (0.625, 0.375, 0.6875, 0.5)
P_BAND = (0.5, 0.25, 0.75, 0.3125)          # hospital wristbands
P_GAUZE = (0.5, 0.3125, 0.75, 0.375)        # one turn of bandage
P_BAG = (0.6875, 0.375, 0.75, 0.5)
P_STRIP = [(0.75 + 0.0625 * i, 0.0, 0.75 + 0.0625 * (i + 1) - 0.004, 0.5) for i in range(4)]
P_TAIL = (0.5, 0.0, 0.5625, 0.25)           # a loose end of bandage
P_PAPER = (0.5625, 0.0, 0.6875, 0.25)       # a shred of the mask's paper


def head_uv(patch, phi, z, z0, z1, wide=230.0):
    return (patch[0] + (patch[2] - patch[0]) * np.clip(0.5 + phi / wide, 0.004, 0.996),
            patch[1] + (patch[3] - patch[1]) * np.clip((z - z0) / (z1 - z0), 0.004, 0.996))


def head_dir(phi):
    r = math.radians(phi)
    return np.array([math.sin(r), -math.cos(r), 0.0])


MASK_Z = (2.47, 2.76)      # the print's patch runs up over the brow: at 512 px the figure's own is too coarse close to
CORE_Z = (2.47, 2.85)


def head_at(body, phi, z, off):
    """The head's outside at an angle (0 in front, + its left) and height, `off` further out."""
    d = head_dir(phi)
    c = np.array([HEAD[0], HEAD[1], z])
    hit = body.ray(c + d * 0.6, -d, 0.6)
    if hit is None:
        return c + d * 0.02
    r = (hit[0] - c).dot(d)
    most = 0.19 if z > 2.45 else 0.10     # never out to the collar
    return c + d * (max(0.02, min(r, most)) + off)


def print_of_mask(body, px, n):
    """The mask's own print, read off the figure by rays: how black each texel of an n x n patch is, crisp again."""
    dark = np.zeros((n, n))
    colour = np.zeros((n, n, 3))
    for i in range(n):
        z = MASK_Z[0] + (MASK_Z[1] - MASK_Z[0]) * (i + 0.5) / n
        for j in range(n):
            d = head_dir(((j + 0.5) / n - 0.5) * 230.0)
            hit = body.ray(np.array([HEAD[0], HEAD[1], z]) + d * 0.6, -d, 0.6)
            if hit is not None:
                c = body.sample(px, hit[0], hit[2])
                colour[i, j] = c
                dark[i, j] = 1.0 if z < 2.654 and c.max() < 0.30 and c.max() - c.min() < 0.08 else 0.0
    dark[: int(n * 0.12)] = 0
    for _ in range(3):
        dark = (dark + np.roll(dark, 1, 0) + np.roll(dark, -1, 0) + np.roll(dark, 1, 1) + np.roll(dark, -1, 1)) / 5
    return dark, colour


def grow(a, k):
    for _ in range(k):
        a = (a * 2 + np.roll(a, 1, 0) + np.roll(a, -1, 0) + np.roll(a, 1, 1) + np.roll(a, -1, 1)) / 6
    return a


def parts_picture(body, px):
    """The added parts' picture, and where each state's mask is torn (a function of angle and height)."""
    s = SIZE
    out = np.zeros((s, s, 4))
    yy, xx = np.mgrid[0:s, 0:s]

    def patch(p, fn):
        a, b, c, d = [int(round(q * s)) for q in p]
        v, u = np.mgrid[0:d - b, 0:c - a]
        u, v = (u + 0.5) / (c - a), (v + 0.5) / (d - b)
        q = np.stack([u * (c - a), v * (d - b), np.full_like(u, a * 1.7 + b)], -1)   # texels, for noise
        out[b:d, a:c] = fn(u, v, q)

    n = s // 2
    ink, face = print_of_mask(body, px, n)
    crisp = step(0.42, 0.55, ink)

    def mask(which):
        def fn(u, v, q):
            phi, z = (u - 0.5) * 230.0, MASK_Z[0] + (MASK_Z[1] - MASK_Z[0]) * v
            edge = tear(which, phi, z)
            c = np.tile(PAPER, u.shape + (1,)) * (0.90 + 0.16 * rough(q, 60, 3))[..., None]
            c = mix(c, np.array([0.56, 0.49, 0.33]), step(0.52, 0.75, rough(q, 90, 5)) * (0.45 if which == 2 else 0.8))
            c = mix(c, np.array([0.45, 0.42, 0.36]), step(0.0, 1.0, 1 - np.abs(rough(q, 34, 9) - 0.5) * 30) * 0.45)      # creases
            k = crisp * (1 - 0.55 * step(0.55, 0.7, rough(q, 14, 21)) * (which == 3))
            c = mix(c, INK, k)
            lip = 1 - step(0.0, 0.012, edge)
            c = mix(c, np.array([0.88, 0.87, 0.80]), lip * 0.9)
            keep = edge > 0
            if which == 2:      # over the paper, its own brow, the eyes sunk to holes
                top = z - (MASK_TOP(phi) - 0.004)
                skin = mix(face, face.mean(-1, keepdims=True) * np.array([1.0, 0.95, 0.87]), 0.35) * 0.92
                for ex in (-22.0, 23.0):
                    e = np.hypot((phi - ex) / 14.0, (z - 2.692) / 0.021)
                    skin = mix(skin, np.array([0.06, 0.045, 0.045]), (1 - step(0.4, 1.25, e)) * 0.93)
                skin = mix(skin, np.array([0.2, 0.16, 0.14]), (1 - step(0.0, 0.010, top)) * 0.7)
                blue = face[..., 2] > face[..., 0] + 0.015
                brow = (top > 0) & ~blue & (np.abs(phi) < 62)
                c = np.where((top > 0)[..., None] & ~keep[..., None], skin, c)
                keep = keep | brow
            return np.concatenate([c, keep[..., None] * 1.0], -1)
        return fn

    def weave(u, v, q, dirt=0.5):
        c = np.tile(GAUZE, u.shape + (1,))
        c = c * (0.84 + 0.16 * noise(q * np.array([0.25, 1, 1]), 1.3, 33) + 0.12 * noise(q * np.array([1, 0.25, 1]), 1.3, 34))[..., None]
        return mix(c, GAUZE_DARK, step(0.42, 0.8, rough(q, 40, 31)) * dirt)

    def core(u, v, q):
        # Turns of gauze round the head, each overlapping the next, with the old ink soaked through where the print was.
        phi, z = (u - 0.5) * 230.0, CORE_Z[0] + (CORE_Z[1] - CORE_Z[0]) * v
        turn = z / 0.034 + 0.55 * np.sin(np.radians(phi) * 0.9 + 0.4) + 0.5 * noise(q, 70, 4)
        f = turn - np.floor(turn)
        c = weave(u, v, q, 0.6) * (0.92 + 0.13 * noise(np.stack([np.floor(turn), 0 * f, 0 * f], -1), 1.0, 8))[..., None]
        c = mix(c, GAUZE_DARK * 0.7, (1 - step(0.0, 0.16, f)) * 0.9)
        c = mix(c, GAUZE * 1.16, step(0.9, 1.0, f) * 0.5)
        zi = np.clip(((z - 0.012 - MASK_Z[0]) / (MASK_Z[1] - MASK_Z[0]) * n).astype(int), 0, n - 1)
        soak = grow(ink, 26)[zi, np.clip((u * n).astype(int), 0, n - 1)] * ((z > MASK_Z[0] + 0.03) & (z < MASK_Z[1] - 0.01))
        c = mix(c, np.array([0.13, 0.12, 0.13]), np.clip(soak * 1.7, 0, 0.88) * (0.75 + 0.5 * noise(q, 9, 6)).clip(0, 1))
        for ex in (-24.0, 25.0):      # the sockets, sunk under the cloth
            d = np.hypot((phi - ex) / 15.0, (z - 2.672) / 0.026)
            c = mix(c, np.array([0.07, 0.05, 0.05]), (1 - step(0.45, 1.25, d + 0.4 * (noise(q, 12, 77) - 0.5))) * 0.95)
        c = c * (1 - 0.5 * step(2.71, 2.80, z))[..., None]      # the crown, black with dust
        return np.concatenate([c, np.ones(u.shape + (1,))], -1)

    def tube(u, v, q):
        c = np.tile(np.array([0.40, 0.40, 0.36]), u.shape + (1,)) * (0.82 + 0.3 * noise(q, 20, 2))[..., None]
        rust = step(0.5, 0.62, rough(q, 17, 12))
        c = mix(c, np.array([0.27, 0.155, 0.10]), rust * 0.9)
        return np.concatenate([c, np.ones(u.shape + (1,))], -1)

    def wire(u, v, q):
        c = mix(np.array([0.46, 0.45, 0.42]), np.array([0.30, 0.19, 0.13]), step(0.4, 0.7, rough(q, 11, 14)))
        return np.concatenate([c, np.ones(u.shape + (1,))], -1)

    def band(u, v, q):
        # Four wristbands, one above the other: plastic with a printed code's bars, no words.
        k = np.floor(v * 4)
        f = v * 4 - k
        base = np.array([[0.80, 0.80, 0.76], [0.52, 0.62, 0.70], [0.74, 0.66, 0.46], [0.72, 0.72, 0.70]])[k.astype(int)]
        bars = (noise(np.stack([np.floor(q[..., 0] / 2), k * 9, k * 0], -1), 1.0, 5) > 0.5) & (u > 0.3) & (u < 0.62) & (f > 0.2) & (f < 0.8)
        c = mix(base * (0.8 + 0.25 * noise(q, 25, 7))[..., None], INK, bars * 0.85)
        c = mix(c, base * 0.45, ((f < 0.12) | (f > 0.9)) * 0.7)
        return np.concatenate([c, np.ones(u.shape + (1,))], -1)

    def gauze(u, v, q):
        c = weave(u, v, q, 0.75) * 0.74
        c = mix(c, GAUZE_DARK * 0.6, (1 - step(0.0, 0.14, v)) * 0.8 + (1 - step(0.0, 0.1, 1 - v)) * 0.45)
        ragged = (v > 0.05 * noise(q, 5, 3)) & (v < 1 - 0.09 * noise(q, 4, 9))
        return np.concatenate([c, ragged[..., None] * 1.0], -1)

    def bag(u, v, q):
        c = np.tile(np.array([0.55, 0.57, 0.50]), u.shape + (1,)) * (0.8 + 0.3 * noise(q, 12, 4))[..., None]
        c = mix(c, np.array([0.28, 0.22, 0.13]), (v < 0.34 + 0.05 * np.sin(u * 9)) * 0.85)
        return np.concatenate([c, np.ones(u.shape + (1,))], -1)

    def strip(k):
        def fn(u, v, q):
            c = np.tile(np.array([0.40, 0.42, 0.33]), u.shape + (1,)) * (0.78 + 0.45 * rough(q, 34, 40 + k))[..., None]
            gx, gy = (q[..., 0] + 7 * k) % 15 - 7.5, (q[..., 1] + 11 * k) % 27 - 13.5
            cross = ((np.abs(gx) < 1.3) & (np.abs(gy) < 4)) | ((np.abs(gy) < 1.3) & (np.abs(gx) < 4))
            c = mix(c, np.array([0.12, 0.14, 0.11]), cross * 0.7)
            c = mix(c, np.array([0.17, 0.13, 0.085]), step(0.35, 0.75, rough(q, 45, 50 + k) + 0.35 * (1 - v)) * 0.8)
            side = np.minimum(u, 1 - u) - 0.10 * rough(q, 16, 60 + k)
            foot = v - 0.32 * noise(np.stack([u * 5, 0 * u, 0 * u + k], -1), 1.0, 70 + k) - 0.03
            keep = (side > 0) & (foot > 0) & (rough(q, 22, 80 + k) < 0.78)
            c = mix(c, np.array([0.48, 0.48, 0.38]), (1 - step(0, 0.07, np.minimum(side, foot))) * 0.75)
            return np.concatenate([c, keep[..., None] * 1.0], -1)
        return fn

    def tail(u, v, q):
        c = weave(u, v, q, 0.9)
        keep = (np.minimum(u, 1 - u) > 0.1 * noise(q, 7, 90)) & (v > 0.25 * noise(np.stack([u * 7, 0 * u, 0 * u], -1), 1.0, 91))
        c = mix(c, GAUZE_DARK, (1 - step(0, 0.5, v)) * 0.6)
        return np.concatenate([c, keep[..., None] * 1.0], -1)

    def shred(u, v, q):
        c = np.tile(PAPER, u.shape + (1,)) * (0.8 + 0.25 * rough(q, 20, 95))[..., None]
        c = mix(c, INK, (np.abs(v - 0.55 - 0.12 * np.sin(u * 4)) < 0.09) * 0.9)
        d = np.minimum(np.minimum(u, 1 - u), np.minimum(v, 1 - v)) - 0.13 * rough(q, 10, 96)
        return np.concatenate([mix(c, np.array([0.88, 0.87, 0.8]), (1 - step(0, 0.05, d)) * 0.8), (d > 0)[..., None] * 1.0], -1)

    patch(P_MASK2, mask(2))
    patch(P_MASK3, mask(3))
    patch(P_CORE, core)
    patch(P_TUBE, tube)
    patch(P_WIRE, wire)
    patch(P_BAND, band)
    patch(P_GAUZE, gauze)
    patch(P_BAG, bag)
    for i, p in enumerate(P_STRIP):
        patch(p, strip(i))
        a, b, c, d = [int(round(k * SIZE)) for k in p]
        out[b:d, a:c, :3] *= 1.55
    patch(P_TAIL, tail)
    patch(P_PAPER, shred)
    keep = out[..., 3] > 0.5
    out[..., :3] = kit.spread(out[..., :3], keep, 8)
    return out


def MASK_TOP(phi):
    return 2.664 - 0.000008 * np.asarray(phi, float) ** 2


def tear(which, phi, z):
    """How far inside what is left of the mask a spot is (metres; below 0 it is torn off)."""
    phi, z = np.asarray(phi, float), np.asarray(z, float)
    q = np.stack([phi * 0.0024, z, np.full_like(z, which * 3.0)], -1)
    jag = (rough(q, 0.05, 17) - 0.5) * 0.11 + (noise(q, 0.012, 23) - 0.5) * 0.014
    x = phi * 0.0024
    if which == 2:      # its left cheek and that half of the grin gone, a long tear from the nose down
        d = (0.018 - x) * 0.88 + (z - 2.565) * 0.48 + jag * 0.9
    else:               # one piece left, its right cheek with the end of the grin
        d = np.minimum((0.030 - x) * 0.94 + (z - 2.565) * 0.34 + jag * 0.8, 2.650 - z + 0.4 * jag)
    top = MASK_TOP(phi) - z
    low = z - 2.498 - 0.000002 * phi ** 2
    return np.minimum(d, np.minimum(np.minimum(top, low), (106 - np.abs(phi)) * 0.0024))


# --- the figure's own texture ---------------------------------------------------------------------------------------
def leg_gap(body, p):
    g = np.full(p.shape[:-1], 1.0)
    for s in (".L", ".R"):
        for a, b in (("thigh", "shin"), ("shin", "foot"), ("foot", "toe")):
            a, b = body.bone(a + s), body.bone(b + s)
            ab = b - a
            t = np.clip((p - a) @ ab / (ab @ ab), 0, 1)
            g = np.minimum(g, np.linalg.norm(p - (a + t[..., None] * ab), axis=-1))
    return g


def sort_triangles(body, px):
    """Which triangles are gown, cap, mask: by colour and place, made whole by their neighbours."""
    c = body.colours(px)
    p = body.co[body.tri].mean(1)
    warm = c[:, 0] - c[:, 1]
    arm = np.abs(p[:, 0]) > 0.2 + 0.1 * (p[:, 2] < 1.9)
    head = p[:, 2] > 2.31
    cap = body.smooth_flags((c[:, 2] > c[:, 0] + 0.02) & (p[:, 2] > 2.5), 4)
    mask = body.smooth_flags(head & (p[:, 1] < HEAD[1] + 0.09) & (p[:, 2] < 2.63) & ((c.min(1) > 0.5) | (c.max(1) < 0.2)), 3)
    gown = (warm < 0.035) & ~head & (p[:, 2] > 0.45)
    gown |= (p[:, 2] < 1.36) & (p[:, 2] > 0.45) & ~arm & (leg_gap(body, p) > 0.085 + 0.03 * step(0.9, 1.35, p[:, 2]))
    gown &= ~((p[:, 2] < 1.15) & (leg_gap(body, p) < 0.05))
    gown = body.smooth_flags(gown, 6) & ~head
    return gown, cap & ~mask, mask


def gown_left(which, p):
    """How far inside what is left of the gown a spot is (metres; below 0 it is gone)."""
    x, y, z = p[..., 0], p[..., 1], p[..., 2]
    ang = np.arctan2(x, -(y + 0.13))                        # 0 in front, + its left
    a = np.stack([np.sin(ang) * 1.0, np.cos(ang) * 1.0, np.zeros_like(ang)], -1)
    strands = noise(a, 0.16, 11)                            # which strips hang long
    fine = (noise(a, 0.07, 12) - 0.5) * 0.13
    if which == 2:
        gone = step(-0.15, 0.25, -np.sin(ang + 0.35))       # its right side
        hem = 0.80 + 0.12 * strands + gone * (1.12 - 1.5 * np.maximum(0, strands - 0.56) / 0.44)
    else:
        hem = 2.02 - 0.10 * np.sin(ang * 2 + 1) - 2.2 * np.maximum(0, strands - 0.66)
    d = z - np.minimum(hem, 2.05) - fine
    q = p * np.array([1, 1, 0.45])
    d = np.minimum(d, (0.66 if which == 3 else 0.80) - rough(q, 0.09, 30 + which))
    d = np.minimum(d, z - (0.80 if which == 2 else 0.74))
    sleeve = (np.abs(x) > 0.225)
    if which == 2:
        d = np.where(sleeve & (x > 0), 2.12 - z * 0 - 0.0 * x - (2.12 + 0.03), d)          # its left sleeve is off
        d = np.where(sleeve & (x < 0), z - 1.80 - fine, d)
    else:
        d = np.where(sleeve, z - 2.06 - fine, d)
    return d


def body_picture(body, px, sorts, which):
    small = kit.shrink(px[..., :3], SIZE)
    pos, nrm, used, tri = body.bake(SIZE)
    gown, cap, mask = [np.where(tri >= 0, f[np.maximum(tri, 0)], False) for f in sorts]
    c = small.copy()
    z = pos[..., 2]
    skin = ~(gown | cap | mask)
    alpha = np.ones(used.shape)
    # Skin gone grey and papery.
    grey = c.mean(-1, keepdims=True) * np.array([1.0, 0.95, 0.87])
    k = 0.35 if which == 2 else 0.6
    worn = mix(c, grey, np.full(used.shape, k)) * ((0.80 if which == 2 else 0.86) + 0.3 * rough(pos, 0.12, 41))[..., None]
    c = np.where(skin[..., None], worn, c)
    # Bandage painted round the hips and thighs, both states; further down and up on the last.
    lo, hi = (0.98, 1.80) if which == 2 else (0.70, 1.92)
    q = pos * np.array([1.0, 1.0, 1.0])
    limb = np.where(z < 1.38, np.sign(pos[..., 0]), 0.0)
    turn = z / 0.052 + 0.9 * np.sin(np.arctan2(pos[..., 0] - limb * 0.11, -(pos[..., 1] + 0.14)) + limb) * 0.55 + 0.5 * noise(q, 0.2, 42)
    f = turn - np.floor(turn)
    g = mix(GAUZE, GAUZE_DARK, step(0.38, 0.8, rough(pos, 0.13, 43)) * 0.75) * np.where(z > 2.45, 0.84, 0.80 if which == 2 else 0.42)[..., None] * (0.90 + 0.2 * noise(np.stack([np.floor(turn), limb, 0 * z], -1), 1.0, 44))[..., None]
    g = mix(g, GAUZE_DARK * 0.65, (1 - step(0, 0.17, f)) * 0.9)
    arm = np.abs(pos[..., 0]) > 0.215
    rag = 0.06 * (noise(pos, 0.05, 45) - 0.5)
    wrap = skin & ~arm & (z > lo + rag) & (z < hi + rag)
    c = np.where(wrap[..., None], g, c)
    # The gown: stained up from the hem, paler where it is torn.
    d = gown_left(which, pos)
    cloth = small * (1.06 if which == 2 else 1.02)
    cloth = mix(cloth, np.array([0.20, 0.155, 0.10]), step(0.45, 0.72, rough(pos * np.array([1, 1, 0.5]), 0.2, 46)) * (0.5 if which == 2 else 0.75))
    cloth = mix(cloth, np.array([0.50, 0.50, 0.40]), (1 - step(0.0, 0.016, d)) * (0.8 if which == 2 else 0.4))
    c = np.where(gown[..., None], cloth, c)
    alpha = np.where((gown & (d < 0)) | ((z < 0.84) & (z > 0.3) & (leg_gap(body, pos) > 0.075)), 0.0, alpha)
    phi = np.degrees(np.arctan2(pos[..., 0] - HEAD[0], -(pos[..., 1] - HEAD[1])))
    mask = mask | ((z > 2.49) & (z < MASK_TOP(phi) + 0.004) & (np.abs(phi) < 98) & (pos[..., 1] < HEAD[1] + 0.03))
    # Mask and (last state) cap are cut out: the parts have what is there now.
    alpha = np.where(mask, 0.0, alpha)
    if which == 3:
        alpha = np.where(cap | ((z > 2.40) & (pos[..., 1] < HEAD[1] + 0.02)) | (z > 2.62), 0.0, alpha)
    else:
        c = np.where(cap[..., None], mix(small * 0.92, np.array([0.30, 0.27, 0.22]), step(0.45, 0.75, rough(pos, 0.07, 47)) * 0.7), c)
        dark = np.array([0.07, 0.05, 0.05])
        for ex in (-0.052, 0.055):     # the eyes sunk to holes
            e = np.hypot((pos[..., 0] - ex) / 0.03, (z - 2.692) / 0.021)
            c = np.where((skin & (pos[..., 1] < HEAD[1]))[..., None], mix(c, dark, (1 - step(0.4, 1.3, e)) * 0.9), c)
    if which == 3:
        # What faces up is dull with dust: under a ceiling's lamps it is no brighter than it was, and no darker before a lens.
        c = c * np.clip(1.0 - 0.55 * np.maximum(nrm[..., 2], 0) + 0.42 * np.maximum(-nrm[..., 1], 0) * (z > 1.10) - 0.14 * (z < 1.1), 0, 2)[..., None]
    c = kit.spread(c, used, 8)
    a = kit.spread(np.repeat(alpha[..., None], 3, -1), used, 8)[..., 0]
    return np.concatenate([c, (a > 0.5)[..., None] * 1.0], -1)


# --- the added parts ------------------------------------------------------------------------------------------------
class Build:
    def __init__(self, body, which):
        self.b, self.which, self.p = body, which, Parts(f"Worn{which}")

    # Bone weights: the frame and the strips swing with the gown's own skirt bones, above the hips with the body.
    def cage(self, p):
        x, y, z = p
        k = float(step(1.62, 1.12, np.array(-z)) if False else 1 - step(1.12, 1.62, np.array(z)))
        left, front = float(step(-0.14, 0.14, np.array(x))), float(1 - step(-0.29, 0.02, np.array(y)))
        w = {"skirt.F.L": k * left * front, "skirt.F.R": k * (1 - left) * front,
             "skirt.B.L": k * left * (1 - front), "skirt.B.R": k * (1 - left) * (1 - front)}
        u = float(step(1.62, 2.0, np.array(z)))
        w["hips"] = (1 - k) * (1 - u)
        w["spine"] = (1 - k) * u * (1 - float(step(1.9, 2.1, np.array(z))))
        w["spine1"] = (1 - k) * u * float(step(1.9, 2.1, np.array(z)))
        return w

    def rigid(self, *names):
        w = {n: 1.0 / len(names) for n in names}
        return lambda p: w

    def skin(self, only=None):
        return lambda p: self.b.near_weights(p, 6, only)

    def hoop(self, z, rx, ry, a0, a1, tilt=(0.0, 0.0), r=0.0135, wob=0.012, seed=1, n=None):
        """A bent bed tube round the body from angle a0 to a1 (degrees, 0 in front, + its left)."""
        n = n or max(6, int(abs(a1 - a0) / 16))
        path = []
        for i in range(n + 1):
            a = math.radians(a0 + (a1 - a0) * i / n)
            q = np.array([[math.sin(a) * 2, math.cos(a) * 2, seed * 5.0]])
            k = 1 + (noise(q, 0.7, 5)[0] - 0.5) * wob * 14
            x, y = math.sin(a) * rx * k, -math.cos(a) * ry * k
            path.append((x, y - 0.135, z + x * tilt[0] + y * tilt[1]))
        self.p.tube(path, r, P_TUBE, self.cage, sides=5, along=3.0)
        return path

    def bar(self, pts, r=0.012, weigh=None, sides=5, patch=P_TUBE, along=2.0):
        self.p.tube(kit.curve(pts, 2), r, patch, weigh or self.cage, sides=sides, along=along)

    def rag(self, top, length, width, kind, lean=(0, 0), seed=1, weigh=None, patch=None, rows=5, face=None):
        """A strip of gown hanging from `top`, facing out from the body, a little waved."""
        top = np.asarray(top, float)
        out = np.array([top[0], top[1] + 0.135, 0.0]) if face is None else np.asarray(face, float)
        out /= np.linalg.norm(out) + 1e-9
        side = np.array([-out[1], out[0], 0.0])
        grid = []
        for i in range(rows + 1):
            t = i / rows
            wave = 0.022 * math.sin(t * 4.2 + seed * 1.7) * t
            c = top + np.array([lean[0] * t, lean[1] * t, -length * t]) + out * (wave + 0.012)
            tw = 0.7 * math.sin(seed * 2.1) * t
            s = side * math.cos(tw) + out * math.sin(tw)
            half = width * 0.5 * (1 - 0.25 * t)
            grid.append([c - s * half, c + out * 0.008, c + s * half])
        self.p.sheet(grid, patch or P_STRIP[kind % 4], weigh or self.cage)

    def wrap(self, a, b, t0, t1, turns, width=0.05, off=0.007, slant=0.35, seed=1, patch=P_GAUZE, reach=0.16, sides=9, row=None, only=None):
        """Turns of bandage round a limb, from t0 to t1 of the way from bone `a` to bone `b`."""
        a, b = (self.b.bone(q) if isinstance(q, str) else np.asarray(q, float) for q in (a, b))
        ax = b - a
        ln = np.linalg.norm(ax)
        ax /= ln
        s = np.cross(ax, (0.0, 1.0, 0.1))
        s /= np.linalg.norm(s)
        o = np.cross(s, ax)
        for k in range(turns):
            t = t0 + (t1 - t0) * (k + 0.5) / turns
            h = (noise(np.array([[k * 3.1, seed * 7.0, 1.0]]), 1.0, 3)[0] - 0.5)
            lean = slant * (1 if k % 2 else -1) * (0.6 + h)
            grid = [[], []]
            for i in range(sides + 1):
                g = 2 * math.pi * (i % sides) / sides + seed
                d = math.cos(g) * s + math.sin(g) * o
                for r, e in ((0, 0.5), (1, -0.5)):
                    c = a + ax * (t * ln + e * width * (1 + 0.4 * h) + math.cos(g + seed) * lean * 0.05)
                    hit = self.b.outside(c, d, reach)
                    rad = (hit[0] - c).dot(d) if hit else 0.03
                    grid[r].append(c + d * (rad + off + 0.002 * (k % 3)))
            u0, v0, u1, v1 = patch
            if row is not None:
                v0, v1 = v0 + (v1 - v0) * ((row + k) % 4) / 4, v0 + (v1 - v0) * ((row + k) % 4 + 1) / 4
            self.p.sheet(grid, (u0, v0, u1, v1), self.skin(only))

    def on(self, a, b, t, d):
        """A place on the skin of a limb, `t` of the way from bone `a` to bone `b`, on its side `d`."""
        c = self.b.bone(a) * (1 - t) + self.b.bone(b) * t
        hit = self.b.outside(c, d, 0.14)
        return hit[0] if hit else c + 0.03 * np.asarray(d) / np.linalg.norm(d)

    def coil(self, a, b, r, turns, wire=0.0055):
        a, b = np.asarray(a, float), np.asarray(b, float)
        n = turns * 7
        path = []
        for i in range(n + 1):
            t = i / n
            g = t * turns * 2 * math.pi
            rr = r * (0.75 + 0.5 * abs(t - 0.5))
            path.append(a + (b - a) * t + np.array([math.cos(g) * rr, math.sin(g) * rr, 0]))
        self.p.tube(path, wire, P_WIRE, self.cage, sides=3, along=4.0, caps=False)

    # --- the head
    def core(self, z0, z1, off, cols=16, rows=9, full=True):
        """The wound gauze under the mask (and, when the cap is gone, the whole head)."""
        grid, uvs = [], []
        half = 180.0 if full else 115.0
        crown = 2.70
        for i in range(rows + 1):
            z = z1 + (z0 - z1) * i / rows
            line, uv = [], []
            for j in range(cols + 1):
                phi = -half + 2 * half * j / cols
                q = head_at(self.b, phi if j < cols or not full else -half, min(z, crown), off)
                if z > crown:      # the crown rounded over, where the cap was
                    k = math.sqrt(max(0.0, 1 - ((z - crown) / (z1 + 0.004 - crown)) ** 2))
                    q = np.array([HEAD[0], HEAD[1] + 0.03, 0]) * (1 - k) + q * k
                    q[2] = z
                line.append(q)
                uv.append(head_uv(P_CORE, phi if abs(phi) <= 113 else math.copysign(226 - abs(phi), phi), z, *CORE_Z))
            grid.append(line)
            uvs.append(uv)
        chin = np.array([HEAD[0], HEAD[1] + 0.02, z0 - 0.018])      # and tucked under the chin
        grid.append([chin + (q - chin) * np.array([0.45, 0.45, 0.2]) for q in grid[-1]])
        uvs.append([(u, max(P_CORE[1] + 0.004, v - 0.03)) for u, v in uvs[-1]])
        self.p.sheet(grid, P_CORE, self.rigid("head"), uvs=uvs)
        if full:
            top = np.mean(grid[0][:-1], 0) + np.array([0, 0, 0.004])
            t = self.p.corner(top, head_uv(P_CORE, 80, z1, *CORE_Z), {"head": 1.0})
            ring = [self.p.corner(q, head_uv(P_CORE, 80 + 8 * math.sin(k), z1 - 0.02, *CORE_Z), {"head": 1.0}) for k, q in enumerate(grid[0][:-1])]
            for k in range(cols):
                self.p.face((ring[k], ring[(k + 1) % cols], t))

    def mask(self, patch, cols=24, rows=13, slip=None):
        """What is left of the paper mask, curling out along its tear."""
        grid, uvs = [], []
        for i in range(rows + 1):
            z = MASK_Z[1] - 0.006 + (MASK_Z[0] + 0.012 - MASK_Z[1] + 0.006) * i / rows
            line, uv = [], []
            for j in range(cols + 1):
                phi = -106.0 + 212.0 * j / cols
                e = float(tear(self.which, phi, z))
                curl = 0.030 * float(1 - step(-0.004, 0.05, np.array(e))) * (z < MASK_TOP(phi) - 0.012)
                line.append(head_at(self.b, *slip(phi, z), 0.017 + curl) if slip else head_at(self.b, phi, z, 0.004 + curl))
                uv.append(head_uv(patch, phi, z, *MASK_Z))
            grid.append(line)
            uvs.append(uv)
        # Only the cells that have paper in them.
        idx = [[self.p.corner(q, uv, {"head": 1.0}) for q, uv in zip(a, b)] for a, b in zip(grid, uvs)]
        for i in range(rows):
            for j in range(cols):
                m = max(float(tear(self.which, -106 + 212 * (j + u) / cols, MASK_Z[1] - 0.006 + (MASK_Z[0] + 0.012 - MASK_Z[1] + 0.006) * (i + v) / rows))
                        for u in (0, 0.5, 1) for v in (0, 0.5, 1))
                if m > 0 or (self.which == 2 and i < 4 and abs(-106 + 212 * (j + 0.5) / cols) < 66):
                    self.p.face((idx[i][j], idx[i + 1][j], idx[i + 1][j + 1], idx[i][j + 1]))


def state2(body):
    b = Build(body, 2)
    b.core(2.502, 2.690, -0.008, cols=16, rows=7, full=False)
    b.mask(P_MASK2)
    # A shred of paper hanging at the tear, by its own fibre.
    b.rag(head_at(body, 4, 2.515, 0.018), 0.075, 0.036, 0, seed=3, weigh=b.rigid("head"), patch=P_PAPER, rows=3, face=head_dir(4))
    # The frame on its right: three tubes from the front round to the back, and the uprights they are tied to.
    b.hoop(1.70, 0.250, 0.185, 14, -168, (0.10, 0.0), seed=1)
    b.hoop(1.34, 0.335, 0.235, 22, -176, (-0.06, 0.05), seed=2)
    b.hoop(0.98, 0.390, 0.270, 8, -150, (0.12, -0.04), seed=3)
    for a, z0, z1, k in ((-22, 1.99, 0.97, 1), (-78, 2.02, 0.80, 2), (-128, 1.98, 0.99, 3)):
        g = math.radians(a)
        pts = []
        for i in range(6):
            t = i / 5
            z = z0 + (z1 - z0) * t
            r = 0.185 + 0.125 * t ** 0.8 + 0.012 * math.sin(t * 5 + k)
            pts.append((math.sin(g + 0.12 * math.sin(t * 4 + k)) * r * (1.10 + 0.18 * t), -math.cos(g) * r * 0.88 - 0.135, z))
        b.bar(pts)
    # One tube sprung open at the hip, its end up and out, a strip still on it.
    b.bar([(-0.20, 0.02, 1.62), (-0.30, 0.03, 1.52), (-0.40, 0.00, 1.56), (-0.455, -0.03, 1.70), (-0.445, -0.06, 1.83)], 0.0135)
    b.rag((-0.405, 0.0, 1.565), 0.50, 0.085, 1, seed=4)
    for a, z, l, w, k in ((-10, 1.72, 0.62, 0.075, 0), (-44, 1.70, 0.34, 0.09, 1), (-60, 1.33, 0.52, 0.10, 2), (-98, 1.68, 0.74, 0.085, 3),
                          (-116, 1.33, 0.44, 0.10, 1), (-146, 1.70, 0.66, 0.08, 2), (-24, 1.00, 0.30, 0.09, 2), (-84, 0.98, 0.26, 0.10, 0)):
        g = math.radians(a)
        r = 0.232 + (1.72 - z) * 0.125
        b.rag((math.sin(g) * r * (1.06 + 0.12 * (1.72 - z)), -math.cos(g) * r * 0.80 - 0.135, z), l, w, k, seed=k + abs(a) * 0.1)
    # Bandage: over the bare shoulder, one thigh, the other shin, with a loose end.
    b.wrap("upperarm.L", "forearm.L", 0.02, 0.52, 5, 0.062, 0.010, seed=1)
    b.wrap("thigh.R", "shin.R", 0.52, 0.98, 5, 0.062, 0.008, seed=2, reach=0.10)
    b.wrap("shin.L", "foot.L", 0.18, 0.62, 5, 0.058, 0.007, seed=3, reach=0.09)
    e = b.on("upperarm.L", "forearm.L", 0.5, (0.6, 0.8, 0))
    b.rag(e, 0.42, 0.05, 0, seed=5, weigh=b.skin(), patch=P_TAIL, face=(0.6, 0.8, 0))
    s = b.on("shin.L", "foot.L", 0.5, (0.2, 1, 0))
    b.rag(s, 0.24, 0.045, 0, seed=8, weigh=b.skin(), patch=P_TAIL, rows=4, face=(0.2, 1, 0))
    b.wrap("forearm.R", "hand.R", 0.62, 0.94, 5, 0.021, 0.006, slant=0.2, seed=4, patch=P_BAND, row=0, reach=0.09)
    return b.p


def state3(body):
    b = Build(body, 3)
    b.core(2.502, 2.825, -0.004, cols=20, rows=15)

    # The one piece of mask has slipped down and swings out from its wire.
    def slip(phi, z):
        g = math.radians(-13)
        a, h = (phi + 45) * 0.0024, z - 2.60
        return -45 + (a * math.cos(g) - h * math.sin(g)) / 0.0024, 2.585 + a * math.sin(g) + h * math.cos(g)
    b.mask(P_MASK3, slip=slip)
    head = b.rigid("head")
    # The wire face the paper was pasted on: a bent oval and three crossing wires, standing off the gauze.
    oval = []
    for i in range(22):
        g = 2 * math.pi * i / 22
        phi, z = 62 * math.sin(g), 2.600 + 0.110 * math.cos(g)
        oval.append(head_at(body, phi, z, 0.012 + 0.007 * math.sin(3 * g)))
    b.p.tube(oval, 0.0055, P_WIRE, head, sides=4, closed=True, along=3.0)
    for za, zb, bow in ((2.640, 2.62, 0.006), (2.555, 2.570, 0.014)):
        b.p.tube([head_at(body, -58 + 116 * i / 6, za + (zb - za) * i / 6, 0.014 + bow * math.sin(math.pi * i / 6)) for i in range(7)], 0.0045, P_WIRE, head, sides=4)
    b.p.tube([head_at(body, 6 + 3 * math.sin(i), 2.71 - 0.215 * i / 6, 0.020) for i in range(7)], 0.0045, P_WIRE, head, sides=4)
    # A wire end sprung loose over the brow, and gauze ends down the back of the neck.
    w0 = head_at(body, 40, 2.68, 0.02)
    b.p.tube([w0, w0 + np.array([0.05, -0.03, 0.02]), w0 + np.array([0.075, -0.01, 0.055])], 0.0045, P_WIRE, head, sides=4)
    for phi, l, k in ((150, 0.34, 1), (-160, 0.46, 2), (118, 0.24, 3)):
        b.rag(head_at(body, phi, 2.58, 0.008), l, 0.036, 0, seed=k * 3, weigh=lambda p: {"head": float(step(2.35, 2.55, np.array(p[2]))) + 0.02, "neck": 1.02 - float(step(2.35, 2.55, np.array(p[2])))},
              patch=P_TAIL, face=head_dir(phi))
    # The whole cage, bent: five tubes (two broken open) and seven uprights, some snapped short.
    b.hoop(1.86, 0.195, 0.165, -150, 160, (0.06, 0.05), seed=11)
    b.hoop(1.58, 0.232, 0.195, -178, 176, (-0.09, 0.04), seed=12)
    b.hoop(1.28, 0.262, 0.222, -160, 130, (0.13, -0.06), seed=13)
    b.hoop(0.98, 0.287, 0.242, -120, 178, (-0.10, 0.10), seed=14)
    b.hoop(0.74, 0.292, 0.250, -40, 150, (0.16, 0.02), seed=15)
    for a, z0, z1, k in ((-18, 2.02, 0.98, 1), (34, 2.04, 0.70, 2), (-72, 2.05, 1.26, 3), (86, 2.05, 0.72, 4), (-124, 2.00, 0.88, 5), (138, 2.02, 0.76, 6), (176, 1.90, 1.24, 7)):
        g = math.radians(a)
        pts = []
        for i in range(6):
            t = i / 5
            z = z0 + (z1 - z0) * t
            r = 0.17 + 0.12 * max(0.0, min(1.0, (2.04 - z) / 1.2)) ** 0.8 + 0.014 * math.sin(t * 5 + k)
            pts.append((math.sin(g + 0.10 * math.sin(t * 4 + k)) * r * 1.06, -math.cos(g) * r * 0.90 - 0.135, z))
        b.bar(pts)
    # Springs of the same bed, sprung out of the cage.
    b.coil((0.12, -0.33, 1.56), (0.17, -0.36, 1.33), 0.032, 5)
    b.coil((-0.16, -0.28, 1.27), (-0.20, -0.33, 1.02), 0.032, 5)
    b.coil((-0.12, 0.05, 1.57), (-0.16, 0.10, 1.36), 0.030, 4)
    for a, z, l, w, k in ((-8, 1.87, 0.72, 0.085, 0), (52, 1.58, 0.56, 0.10, 1), (-52, 1.57, 0.66, 0.095, 2), (100, 1.85, 0.96, 0.09, 3),
                          (-100, 1.58, 0.58, 0.10, 0), (150, 1.58, 0.80, 0.10, 1), (-150, 1.86, 0.95, 0.09, 2), (18, 1.28, 0.50, 0.09, 3),
                          (74, 0.98, 0.36, 0.10, 2), (-34, 1.27, 0.42, 0.09, 1), (124, 0.98, 0.34, 0.10, 0), (-128, 1.27, 0.46, 0.09, 3), (178, 1.27, 0.5, 0.1, 2)):
        g = math.radians(a)
        r = 0.195 + (1.86 - z) * 0.09
        b.rag((math.sin(g) * r, -math.cos(g) * r * 0.86 - 0.135, z), l, w, k, seed=k + abs(a) * 0.1)
    # The drip pole, bent over its left shoulder, tied on at the back, a flat bag on its hook.
    back = lambda p: {"spine2": 0.75, "spine1": 0.25}
    top = np.array([0.20, 0.07, 2.62])
    b.bar([(0.10, 0.045, 1.96), (0.115, 0.080, 2.08), (0.135, 0.10, 2.25), (0.17, 0.10, 2.47), (0.215, 0.05, 2.60), (0.285, -0.03, 2.635), (0.345, -0.10, 2.585)], 0.013, back)
    b.p.tube([(0.225, 0.045, 2.605), (0.27, 0.09, 2.64), (0.325, 0.12, 2.615), (0.33, 0.10, 2.575)], 0.007, P_TUBE, back, sides=4)
    b.p.tube([(0.345, -0.10, 2.585), (0.362, -0.115, 2.555), (0.35, -0.10, 2.53)], 0.007, P_TUBE, back, sides=4)
    bag = [[(0.35 + (j - 1) * w, -0.10 + (j - 1) * w * 0.5, 2.535 - h) for j in range(3)] for h, w in ((0.0, 0.018), (0.03, 0.045), (0.13, 0.052), (0.18, 0.03))]
    b.p.sheet(bag, P_BAG, back, thick=0.016)
    b.p.tube([(0.35, -0.10, 2.355), (0.355, -0.09, 2.26), (0.34, -0.06, 2.17), (0.32, -0.07, 2.08)], 0.005, P_BAG, back, sides=3)
    # Bandage on both arms and legs; wristbands up one forearm.
    b.wrap("upperarm.L", "forearm.L", 0.04, 0.92, 8, 0.066, 0.010, seed=1)
    b.wrap("upperarm.R", "forearm.R", 0.04, 0.5, 5, 0.062, 0.010, seed=6)
    b.wrap("thigh.R", "shin.R", 0.60, 0.98, 4, 0.066, 0.008, seed=2, reach=0.10)
    b.wrap("shin.R", "foot.R", 0.40, 0.95, 5, 0.060, 0.007, seed=7, reach=0.09)
    b.wrap("shin.L", "foot.L", 0.02, 0.62, 6, 0.060, 0.007, seed=3, reach=0.09)
    b.wrap("forearm.R", "hand.R", 0.18, 0.95, 11, 0.021, 0.006, slant=0.2, seed=4, patch=P_BAND, row=0, reach=0.09, sides=8)
    e = b.on("upperarm.L", "forearm.L", 0.9, (0.6, 0.8, 0))
    b.rag(e, 0.50, 0.055, 0, seed=5, weigh=b.skin(), patch=P_TAIL, face=(0.6, 0.8, 0))
    s = b.on("shin.R", "foot.R", 0.6, (-0.2, 1, 0))
    b.rag(s, 0.22, 0.05, 0, seed=8, weigh=b.skin(), patch=P_TAIL, rows=4, face=(-0.2, 1, 0))
    return b.p


def main():
    body = Body(os.path.join(ENT, "orderly_v2.glb"))
    px = kit.image_pixels(next(i for i in bpy.data.images if i.size[0] == 1024))
    sorts = sort_triangles(body, px)
    body.without(sorts[0])
    kit.save_webp(parts_picture(body, px), os.path.join(ENT, "orderly_worn_parts.webp"))
    for w in (2, 3):
        kit.save_webp(body_picture(body, px, sorts, w), os.path.join(ENT, f"orderly_worn_body{w}.webp"))
    m = kit.material("Orderly_worn")
    kit.export(body, [state2(body).build(body, [m]), state3(body).build(body, [m])], os.path.join(ENT, "orderly_worn.glb"))


main()
