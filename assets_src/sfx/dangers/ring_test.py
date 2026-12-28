"""The ring test's two returns (godot/assets/sfx/dangers/ring_test/*.ogg), made from recordings the game already has and nothing else:
no service, nothing downloaded. Needs ffmpeg and numpy. Run from the checkout root:

  python assets_src/sfx/dangers/ring_test.py

  full   a solid trunk: one firm note, steady, over in under a second (the toy bar an octave down, a drawer's knock under its first moment)
  low    an empty one: a low knock that comes back twice from inside, each time weaker and a little lower, over a note that wavers
         (two toy bars far down, a few beats a second apart; a drawer and a cell's bunk, slowed)

They are told apart with the eyes shut by length, by pitch and by what they do, never by loudness: both are brought to one loudness, the
effects' line of assets/sfx/MIX.md, peaks to -2 dB. Neither uses the garden's own notes (the standpipes' 174.6, 293.7 and 493.9 Hz) or
anything above 1 kHz to speak of, where badges and shears are.
"""
import os
import re
import subprocess
import tempfile

import numpy as np

S = "godot/assets/sfx"
O = S + "/dangers/ring_test"
RATE = 44100
LUFS = -20.5


def load(name, speed=1.0):
    """A recording, played at another speed, from its first sound on."""
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", "%s/%s.ogg" % (S, name), "-af", "aformat=channel_layouts=mono,aresample=44100,asetrate=%d,aresample=44100" % round(RATE * speed),
                          "-f", "f32le", "-ac", "1", "-ar", str(RATE), "-"], stdout=subprocess.PIPE, check=True).stdout
    a = np.frombuffer(raw, dtype=np.float32).astype(np.float64)
    a = a / np.abs(a).max()
    return a[np.argmax(np.abs(a) > 0.05):]


def lay(out, a, at, gain=1.0):
    i = int(at * RATE)
    n = min(len(a), len(out) - i)
    out[i:i + n] += a[:n] * gain


def fade(a, last):
    n = min(len(a), int(last * RATE))
    a = a.copy()
    a[-n:] *= np.linspace(1, 0, n) ** 2
    return a


def dies(a, half):
    """Falls to half every `half` seconds."""
    return a * 0.5 ** (np.arange(len(a)) / RATE / half)


def duller(a, hz):
    f = np.fft.rfft(a)
    f /= 1.0 + (np.fft.rfftfreq(len(a), 1 / RATE) / hz) ** 4
    return np.fft.irfft(f, len(a))


def write(name, a):
    os.makedirs(O, exist_ok=True)
    a = np.concatenate([a, np.zeros(int(0.05 * RATE))])
    with tempfile.TemporaryDirectory() as d:
        w = d + "/a.wav"
        subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "f32le", "-ac", "1", "-ar", str(RATE), "-i", "-", "-c:a", "pcm_f32le", w], input=(a / np.abs(a).max() * 0.5).astype(np.float32).tobytes(), check=True)
        said = subprocess.run(["ffmpeg", "-hide_banner", "-nostats", "-i", w, "-af", "apad=pad_dur=3,ebur128", "-f", "null", "-"], stderr=subprocess.PIPE).stderr.decode()
        i = max(float(x) for x in re.findall(r"M:\s*(-?[\d.]+)", said))   # the loudest 0.4 s: they are of different lengths
        subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", w, "-af", "volume=%.2fdB,alimiter=limit=0.79:level=false:attack=1:release=60" % (LUFS + 2.5 - i), "-c:a", "libvorbis", "-q:a", "5",
                        "-map_metadata", "-1", "-bitexact", "%s/%s.ogg" % (O, name)], check=True)
        print("%s: %.2f s, %.1f as cut (its loudest 0.4 s), %.1f asked, %d bytes" % (name, len(a) / RATE, i, LUFS + 2.5, os.path.getsize("%s/%s.ogg" % (O, name))))


def full():
    out = np.zeros(int(0.75 * RATE))
    lay(out, load("dangers/playthings/playthings_bar", 0.50), 0.0, 1.0)
    lay(out, fade(load("search/drawer_1", 0.95)[:int(0.12 * RATE)], 0.10), 0.0, 0.35)
    return fade(duller(out, 1400.0), 0.30)


def low():
    out = np.zeros(int(2.9 * RATE))
    knock, bunk = load("search/drawer_1", 0.62), load("prison/bunk", 0.50)[int(0.86 * RATE):]
    for k, (at, loud) in enumerate([(0.0, 1.0), (0.72, 0.62), (1.44, 0.38)]):
        down = 1.0 - 0.06 * k
        lay(out, fade(load("search/drawer_1", 0.62 * down)[:int(0.50 * RATE)], 0.30), at, 0.8 * loud)
        lay(out, fade(bunk[:int(0.45 * RATE)], 0.35), at, 0.5 * loud)
        for speed in (0.285, 0.276):
            lay(out, dies(load("dangers/playthings/playthings_bar", speed * down)[:int(1.4 * RATE)], 0.45), at, 0.55 * loud)
    return fade(duller(out, 900.0), 0.8)


write("full", full())
write("low", low())
