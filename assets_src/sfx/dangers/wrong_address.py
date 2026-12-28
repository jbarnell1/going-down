"""The wrong address's sounds (godot/assets/sfx/dangers/wrong_address/*.ogg), made from recordings the game already has and nothing
else: no service, nothing downloaded. Needs ffmpeg and numpy. Run from the checkout root:

  python assets_src/sfx/dangers/wrong_address.py

  ring   a telephone's bell: the prison's counter bell struck twenty times a second at two pitches, twice, the last stroke left to ring
  crank  one turn of a hand generator, to be looped: the tin toy's winding, slowed to half, its two ends laid over each other
  tick   the wire's jerk on a porcelain knob: a stapler's click, quick and thin, with a grain of the counter bell on it

None of it is the Rigger's: his line's warning is playroom/net_flap.ogg and his arm's is ward/flex_*.ogg, and neither is used here.
Loudness by assets/sfx/MIX.md against the voice (V = -16.1 LUFS): each file is brought to its line below, peaks to -2 dB.
"""
import os
import re
import subprocess
import tempfile

import numpy as np

S = "godot/assets/sfx"
O = S + "/dangers/wrong_address"
RATE = 44100


def load(name, speed=1.0):
    """A recording, played at another speed."""
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", "%s/%s.ogg" % (S, name), "-af", "aformat=channel_layouts=mono,aresample=44100,asetrate=%d,aresample=44100" % round(RATE * speed),
                          "-f", "f32le", "-ac", "1", "-ar", str(RATE), "-"], stdout=subprocess.PIPE, check=True).stdout
    a = np.frombuffer(raw, dtype=np.float32).astype(np.float64)
    start = np.argmax(np.abs(a) > 0.03 * np.abs(a).max())
    return a[start:] / np.abs(a).max()


def lay(out, a, at, gain=1.0):
    i = int(at * RATE)
    n = min(len(a), len(out) - i)
    out[i:i + n] += a[:n] * gain


def fade(a, last):
    n = min(len(a), int(last * RATE))
    a = a.copy()
    a[-n:] *= np.linspace(1, 0, n) ** 2
    return a


def write(name, a, lufs, keep=""):
    os.makedirs(O, exist_ok=True)
    with tempfile.TemporaryDirectory() as d:
        w = d + "/a.wav"
        subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "f32le", "-ac", "1", "-ar", str(RATE), "-i", "-", "-c:a", "pcm_f32le", w], input=(a / np.abs(a).max() * 0.5).astype(np.float32).tobytes(), check=True)
        said = subprocess.run(["ffmpeg", "-hide_banner", "-nostats", "-stream_loop", "20", "-i", w, "-af", "ebur128", "-f", "null", "-"], stderr=subprocess.PIPE).stderr.decode()
        i = float(re.findall(r"I:\s+(-?[\d.]+) LUFS", said)[-1])
        subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", w, "-af", "volume=%.2fdB,alimiter=limit=0.79:level=false:attack=1:release=60" % (lufs - i), "-c:a", "libvorbis", "-q:a", "4",
                        "-map_metadata", "-1", "-bitexact", "%s/%s.ogg" % (O, name)], check=True)
        print("%s: %.2f s, %.1f LUFS as cut, %.1f asked, %d bytes" % (name, len(a) / RATE, i, lufs, os.path.getsize("%s/%s.ogg" % (O, name))))


def ring():
    high, low = load("prison/teller_ding", 1.32), load("prison/teller_ding", 1.12)
    out = np.zeros(int(2.6 * RATE))
    for burst in (0.0, 0.85):
        for k in range(12):
            a = high if k % 2 == 0 else low
            last = k == 11
            lay(out, a if last else fade(a[:int(0.16 * RATE)], 0.10), burst + 0.05 * k, 0.8 + 0.2 * (k % 3 == 0))
    return fade(out, 0.9)


def crank():
    a = load("shop/toy_wind", 0.55)
    long, over = int(0.75 * RATE), int(0.12 * RATE)
    a = a[int(0.12 * RATE):][:long + over]
    up = np.sqrt(np.linspace(0, 1, over))
    out = a[:long].copy()
    out[:over] = a[:over] * up + a[long:long + over] * up[::-1]
    return out


def tick():
    out = np.zeros(int(0.16 * RATE))
    click = np.diff(load("annex/staple_soft", 1.7)[:int(0.05 * RATE)], prepend=0.0)   # its edge alone
    lay(out, fade(click / np.abs(click).max(), 0.045), 0.0, 1.0)
    lay(out, fade(load("prison/teller_ding", 2.3)[:int(0.09 * RATE)], 0.085), 0.002, 0.28)
    return fade(out, 0.05)


write("ring", ring(), -20.1)
write("crank", crank(), -19.6)
write("tick", tick(), -22.6)
