"""Rebuild the ceiling grabber's sounds (danger DG7) from nothing: plain synthesis, no recordings, no services.

    python assets_src/sfx/dangers/grabber.py

Writes godot/assets/sfx/dangers/grabber/*.wav (16-bit mono, 22.05 kHz), each at its mix category's loudness. Every sound comes from a fixed
seed, so a rebuild makes the same files. What each is for is in godot/assets/sfx/dangers/grabber/SOURCES.md.
"""
from pathlib import Path
import wave

import numpy as np

ROOT = Path(__file__).resolve().parents[3]
OUT = ROOT / "godot" / "assets" / "sfx" / "dangers" / "grabber"
SR = 44100
rng = np.random.default_rng(7707)


def t_of(seconds):
    return np.arange(int(seconds * SR)) / SR


def noise(n):
    return rng.uniform(-1.0, 1.0, n)


def biquad(x, kind, f, q=0.7):
    """RBJ biquad: kind 'lp', 'hp' or 'bp' (constant peak), f in Hz."""
    w = 2 * np.pi * f / SR
    a = np.sin(w) / (2 * q)
    c = np.cos(w)
    if kind == "lp":
        b0, b1, b2 = (1 - c) / 2, 1 - c, (1 - c) / 2
    elif kind == "hp":
        b0, b1, b2 = (1 + c) / 2, -(1 + c), (1 + c) / 2
    else:
        b0, b1, b2 = a, 0.0, -a
    a0, a1, a2 = 1 + a, -2 * c, 1 - a
    b0, b1, b2, a1, a2 = b0 / a0, b1 / a0, b2 / a0, a1 / a0, a2 / a0
    y = np.zeros_like(x)
    x1 = x2 = y1 = y2 = 0.0
    for i in range(len(x)):
        v = b0 * x[i] + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2
        x2, x1, y2, y1 = x1, x[i], y1, v
        y[i] = v
    return y


def place(buf, snd, at):
    i = int(at * SR)
    if i >= len(buf):
        return
    n = min(len(snd), len(buf) - i)
    buf[i:i + n] += snd[:n]


def click(bright=2800.0, amp=1.0, dry=True):
    """One tooth of the reel's ratchet: a dry tick with a small metal ping and a knock."""
    t = t_of(0.05)
    tick = noise(len(t)) * np.exp(-t * 900.0)
    ping = np.sin(2 * np.pi * bright * t) * np.exp(-t * (260.0 if dry else 120.0)) * 0.5
    knock = np.sin(2 * np.pi * 190.0 * t) * np.exp(-t * 140.0) * 0.6
    return (biquad(tick, "bp", bright * 0.8, 1.2) * 1.4 + ping + knock) * amp


def enamel(seconds, base=600.0, decay=6.0, amp=1.0, spread=1.0):
    """A struck enamel shade: inharmonic bell partials, the high ones dying first."""
    t = t_of(seconds)
    out = np.zeros_like(t)
    for ratio, a, d in [(1.0, 1.0, 1.0), (1.88, 0.7, 1.4), (2.87, 0.5, 2.0), (4.0, 0.32, 2.8), (5.3, 0.2, 3.6)]:
        f = base * ratio * (1.0 + 0.004 * spread * rng.uniform(-1, 1))
        out += np.sin(2 * np.pi * f * t + rng.uniform(0, 6.28)) * a * np.exp(-t * decay * d)
    hit = biquad(noise(len(t)), "hp", 1800.0) * np.exp(-t * 120.0) * 0.6
    return (out * 0.5 + hit) * amp


def thump(seconds=0.25, f=70.0, amp=1.0):
    t = t_of(seconds)
    body = np.sin(2 * np.pi * f * t * (1.0 - 0.3 * t)) * np.exp(-t * 18.0)
    cloth = biquad(noise(len(t)), "lp", 700.0) * np.exp(-t * 40.0) * 2.0
    return (body + cloth) * amp


def norm(x, peak_db=-4.0):
    m = np.max(np.abs(x)) or 1.0
    return x / m * (10 ** (peak_db / 20.0))


def fade(x, a=0.005, b=0.02):
    n = len(x)
    ia, ib = int(a * SR), int(b * SR)
    if ia:
        x[:ia] *= np.linspace(0, 1, ia)
    if ib:
        x[n - ib:] *= np.linspace(1, 0, ib)
    return x


def loop_seam(x, ms=30):
    """Cross-fade the end into the start so a loop has no click."""
    n = int(ms / 1000 * SR)
    head = x[:n].copy()
    tail = x[-n:].copy()
    ramp = np.linspace(0, 1, n)
    x[:n] = head * ramp + tail * (1 - ramp)
    return x[:-n]


# The game's mix (godot/assets/sfx/MIX.md; client/dangers/kind_view.gd BANDS): every stream's loudness is set here, in
# the file, to the middle of its category's band, measured exactly as KindView.measure() does (the RMS in dBFS of the
# samples above -50 dBFS), its peak kept at or under -1.5 dBFS by a soft limiter on the loudest samples.
BANDS = {"effect": (-25.1, -19.1), "room": (-29.1, -23.1), "scare": (-19.1, -12.1)}
OUT_SR = 22050


def loudness(x):
    a = np.abs(x)
    keep = x[a >= 10 ** (-50 / 20)]
    return 10 * np.log10(np.mean(keep * keep)) if len(keep) else -np.inf


def to_band(x, category, lift=0.0):
    lo, hi = BANDS[category]
    target = min(hi - 0.8, (lo + hi) / 2 + lift)
    ceiling = 10 ** (-1.5 / 20)
    for _ in range(12):
        x = x * 10 ** ((target - loudness(x)) / 20)
        m = np.max(np.abs(x))
        if m <= ceiling:
            break
        # Soft-limit only what is over the knee, then measure again.
        knee = ceiling * 0.6
        over = np.abs(x) > knee
        x[over] = np.sign(x[over]) * (knee + (ceiling - knee) * np.tanh((np.abs(x[over]) - knee) / (ceiling - knee)))
    return np.clip(x, -ceiling, ceiling)


def write(name, x, category, lift=0.0):
    """16-bit mono WAV at 22.05 kHz (Godot measures and loops WAV headless), its loudness in its category's band."""
    OUT.mkdir(parents=True, exist_ok=True)
    x = biquad(biquad(np.asarray(x, dtype=float), "lp", 9000.0), "lp", 9000.0)[:: SR // OUT_SR]   # 44.1 -> 22.05 kHz
    x = to_band(np.asarray(x, dtype=float), category, lift)
    pcm = np.round(x * 32767).astype("<i2")
    with wave.open(str(OUT / (name + ".wav")), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(OUT_SR)
        w.writeframes(pcm.tobytes())
    print("wrote", name, category, round(len(x) / OUT_SR, 2), "s, loudness %.1f dBFS, peak %.1f dBFS" % (loudness(x), 20 * np.log10(np.max(np.abs(x)))))


# hum: the bulb's filament buzz (100 Hz and odd partials) with a slow wobble and the odd crackle. Loops on 2 s.
t = t_of(2.03)
wob = 1.0 + 0.18 * np.sin(2 * np.pi * 0.5 * t) + 0.07 * np.sin(2 * np.pi * 3.5 * t)
buzz = sum(np.sin(2 * np.pi * f * t) * a for f, a in [(100, 1.0), (300, 0.5), (500, 0.28), (700, 0.16), (900, 0.09), (1300, 0.05)])
rasp = biquad(noise(len(t)), "bp", 2400.0, 2.0) * (0.5 + 0.5 * np.sign(np.sin(2 * np.pi * 100 * t))) * 0.35
hum = (buzz * 0.5 + rasp) * wob
for at in rng.uniform(0.1, 1.9, 5):
    place(hum, click(5200.0, 0.25), at)
# The filament's own tell: a thin glassy ping now and then (2.9 and 4.1 kHz, a 60 ms ring), which no ceiling tube makes,
# so on the Clinic and the Annex the lamp's hum cannot pass for the strip lights. Fixed times: no random draws.
for at, f in [(0.31, 2900.0), (0.97, 4100.0), (1.42, 2900.0), (1.78, 3500.0)]:
    tp = t_of(0.08)
    place(hum, np.sin(2 * np.pi * f * tp) * np.exp(-tp * 55.0) * 0.55, at)
write("hum", norm(loop_seam(hum), -6.0), "room")

# breathe: every four seconds three dry clicks as the cord pays out a hand's width, a faint creak, three as it takes up.
# A dull wooden ratchet tick (1.3 to 1.5 kHz), well below the Annex stapler's bright metal, lifted in its band.
b = np.zeros(int(4.0 * SR))
for i in range(3):
    place(b, click(1500.0, 1.0), 0.05 + i * 0.12)
    place(b, click(1350.0, 0.7), 1.55 + i * 0.13)
cr = t_of(1.2)
creak = biquad(noise(len(cr)), "bp", 520.0, 6.0) * (0.5 + 0.5 * np.sin(2 * np.pi * 9.0 * cr)) * np.sin(np.pi * cr / 1.2) * 0.5
place(b, creak, 0.35)
write("breathe", norm(b, -6.0), "room", 2.5)

# whirr: the reel let go, teeth faster and higher over 0.6 s, the bulb crackling, a clunk at the end of the drop.
w = np.zeros(int(0.85 * SR))
at, rate = 0.0, 14.0
while at < 0.6:
    k = at / 0.6
    place(w, click(2200.0 + 2600.0 * k, 0.6 + 0.4 * k), at)
    at += 1.0 / rate
    rate = 14.0 + 70.0 * k * k
for at in rng.uniform(0.0, 0.6, 9):
    place(w, click(6000.0, 0.3), at)
place(w, thump(0.2, 120.0, 0.8), 0.6)
place(w, enamel(0.25, 900.0, 14.0, 0.25), 0.6)
write("whirr", norm(fade(w), -3.0), "effect")

# clasp: a hollow enamel clang as the shade swings in, a cloth thump as the fingers take the collar, the cord jerking.
c = np.zeros(int(1.2 * SR))
place(c, enamel(1.1, 610.0, 5.0, 0.9), 0.0)
place(c, thump(0.3, 85.0, 1.0), 0.05)
for i in range(4):
    place(c, click(2400.0, 0.5), 0.25 + i * 0.05)
write("clasp", norm(fade(c), -2.0), "scare")

# creak: the loaded cord, a slow stick-slip, swelling twice in its 3 s (a loop while someone hangs).
t = t_of(3.03)
grain = np.zeros_like(t)
at = 0.0
while at < 3.0:
    g = t_of(0.03)
    place(grain, np.sin(2 * np.pi * rng.uniform(380, 520) * g) * np.exp(-g * 90.0), at)
    at += rng.uniform(0.07, 0.16)
swell = 0.35 + 0.65 * np.sin(np.pi * (t % 1.5) / 1.5) ** 2
cr = (biquad(grain, "bp", 470.0, 3.0) * 2.0 + biquad(noise(len(t)), "bp", 300.0, 8.0) * 0.15) * swell
write("creak", norm(loop_seam(cr), -8.0), "effect")

# kick: the shade rattled by a hung player's kick: a tinny double rattle and a soft knock.
k = np.zeros(int(0.7 * SR))
for i, at in enumerate([0.0, 0.07, 0.13, 0.22]):
    place(k, enamel(0.4, 820.0 + 60 * i, 16.0, 0.6 - 0.1 * i), at)
place(k, thump(0.2, 95.0, 0.6), 0.0)
write("kick", norm(fade(k), -4.0), "effect")

# whoosh: it lunges at nothing: air past the shade, a light clang as it checks on its cord.
t = t_of(0.9)
air = biquad(noise(len(t)), "bp", 900.0, 0.8) * np.sin(np.pi * np.clip(t / 0.5, 0, 1)) ** 2
wh = air * 1.2
place(wh, enamel(0.5, 700.0, 9.0, 0.45), 0.42)
write("whoosh", norm(fade(wh), -4.0), "effect")

# clang: the miss on a lone player: the shade slammed against its own cord, loud and bright, a long ring.
cl = np.zeros(int(1.8 * SR))
place(cl, enamel(1.8, 560.0, 2.6, 1.0), 0.0)
place(cl, enamel(1.2, 1210.0, 4.0, 0.5), 0.01)
place(cl, thump(0.2, 110.0, 0.7), 0.0)
write("clang", norm(fade(cl), -1.5), "scare")

# rasp: something cutting the cord: short strokes of gritty noise (a loop while a crewmate cuts).
t = t_of(1.23)
r = np.zeros_like(t)
for i in range(4):
    s = t_of(0.26)
    stroke = biquad(noise(len(s)), "bp", 3000.0 + 400 * (i % 2), 1.5) * np.sin(np.pi * s / 0.26) ** 0.7
    stroke += biquad(noise(len(s)), "bp", 1200.0, 3.0) * 0.4 * np.sin(np.pi * s / 0.26)
    place(r, stroke, i * 0.3)
write("rasp", norm(loop_seam(r), -6.0), "effect")

# snap: the cord parts (a low twang), then the shade crashes to the floor: a big clang, the bulb's glass, a rattle.
sn = np.zeros(int(2.4 * SR))
t = t_of(0.6)
twang = (np.sin(2 * np.pi * 140.0 * t * (1 + 0.1 * np.exp(-t * 20))) + 0.4 * np.sin(2 * np.pi * 283.0 * t)) * np.exp(-t * 7.0)
place(sn, twang * 0.8, 0.0)
place(sn, click(3000.0, 1.0), 0.0)
place(sn, enamel(1.9, 520.0, 3.2, 1.0), 0.36)
place(sn, thump(0.3, 80.0, 1.0), 0.36)
for at in rng.uniform(0.38, 0.6, 7):
    gl = t_of(0.08)
    place(sn, np.sin(2 * np.pi * rng.uniform(4500, 8000) * gl) * np.exp(-gl * 70.0) * 0.35, at)
for i, at in enumerate([0.62, 0.78, 0.9, 0.98, 1.04]):
    place(sn, enamel(0.35, 700.0 + 40 * i, 14.0, 0.45 * (0.8 ** i)), at)
write("snap", norm(fade(sn), -1.5), "effect")

# let_go: the reel runs out, then a body lands.
lg = np.zeros(int(1.7 * SR))
at, rate = 0.0, 50.0
while at < 0.55:
    place(lg, click(3200.0 - 1800.0 * at, 0.6), at)
    at += 1.0 / rate
    rate = max(12.0, rate - 1.2)
place(lg, thump(0.45, 60.0, 1.2), 0.85)
place(lg, enamel(0.4, 800.0, 12.0, 0.25), 0.6)
write("let_go", norm(fade(lg), -3.0), "effect")

# rearm: the reel winds the cord back up after a lunge: a short run of ratchet ticks, quickening and rising, a stop clunk,
# and the bulb's buzz coming back. (Last in this file so every sound above keeps its own random draws.)
ra = np.zeros(int(1.0 * SR))
at, rate = 0.0, 9.0
while at < 0.55:
    k = at / 0.55
    place(ra, click(1300.0 + 700.0 * k, 0.55 + 0.4 * k), at)
    at += 1.0 / rate
    rate = 9.0 + 22.0 * k
place(ra, thump(0.15, 140.0, 0.5), 0.58)
tt = t_of(0.4)
place(ra, np.sin(2 * np.pi * 100 * tt) * np.sin(np.pi * tt / 0.4) * 0.25, 0.55)
write("rearm", norm(fade(ra), -4.0), "effect")
