"""Rebuild the sound of a station lamp striking (borrowed light, BL1) from nothing: plain synthesis, no recordings, no services.

    python assets_src/sfx/dangers/borrowed_light.py

Writes godot/assets/sfx/dangers/borrowed_light/strike.wav (16-bit mono, 44.1 kHz): a starter's dry snap and the glass ringing
after it for a tenth of a second, all of it above the relay's clunk, so that lamps which come up one after the other are heard
one by one. A fixed seed: a rebuild makes the same file.
"""
from pathlib import Path
import wave

import numpy as np

OUT = Path(__file__).resolve().parents[3] / "godot" / "assets" / "sfx" / "dangers" / "borrowed_light"
SR = 44100
rng = np.random.default_rng(1407)

t = np.arange(int(0.16 * SR)) / SR
snap = rng.uniform(-1.0, 1.0, len(t))
snap = np.diff(np.concatenate([[0.0], snap])) * np.exp(-t * 420.0)
glass = sum(a * np.sin(2 * np.pi * f * t + p) * np.exp(-t * d) for f, a, p, d in
            [(2650.0, 1.0, 0.3, 48.0), (4120.0, 0.6, 1.1, 62.0), (6230.0, 0.35, 2.0, 90.0)])
second = np.zeros_like(t)
n = int(0.022 * SR)
second[n:] = snap[:-n] * 0.5
out = 0.8 * snap + 0.55 * glass * np.minimum(1.0, t / 0.0008) + second
out *= np.minimum(1.0, (t[-1] - t) / 0.02)
out *= 0.5 / np.max(np.abs(out))
OUT.mkdir(parents=True, exist_ok=True)
with wave.open(str(OUT / "strike.wav"), "wb") as w:
    w.setnchannels(1)
    w.setsampwidth(2)
    w.setframerate(SR)
    w.writeframes((np.clip(out, -1.0, 1.0) * 32767.0).astype("<i2").tobytes())
loud = out[np.abs(out) > 10 ** (-50 / 20)]
print("strike.wav %.2f s, %.1f dBFS, peak %.1f" % (len(out) / SR, 20 * np.log10(np.sqrt(np.mean(loud ** 2))), 20 * np.log10(np.max(np.abs(out)))))
