// Rebuilds the big toys' own sounds (godot/assets/sfx/dangers/playthings/*.ogg) from nothing: every sample is
// arithmetic on a seeded generator, so the same files come out every time. No recording, no service.
//   node assets_src/sfx/dangers/playthings.mjs [--out=<folder>]
// ffmpeg (on PATH, or FFMPEG) only encodes the finished samples to mono Ogg Vorbis (quality 5).
//
// Two things hold for all of them. Most of each lies between 200 and 1300 Hz: a wall takes nearly everything over that
// (client/dangers/kind_view.gd MUFFLED_CUTOFF_HZ), and a crew in the next room must hear a toy worked. And none is a dry
// tick near 2.4 kHz, which is the instrument's own.
//
//   playthings_wind     1.2 s loop: a big key turned, wooden teeth in pairs, the spring groaning under them. The game
//                       plays it higher as the stage fills.
//   playthings_let_go   the key let go before it was full: the pawl catches, the spring sags.
//   playthings_bar      a chime's bar, one note (784 Hz), played lower for the four bars (0.5 to 0.841 of its speed).
//   playthings_wrong    a wrong note: all four bars knocked and stopped at once, sour and dull.
//   playthings_tick     the marble taking one turning piece: a knock on hollow wood.
//   playthings_clatter  the marble fallen out: it bounces in the tin tray, quicker and quicker, and lies.
//   playthings_bell     the marble's bell: a small brass bell rung three times by its clapper.
import { spawnSync } from 'node:child_process';
import { mkdirSync, writeFileSync, rmSync, statSync, mkdtempSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { tmpdir } from 'node:os';
import { fileURLToPath } from 'node:url';

const here = dirname(fileURLToPath(import.meta.url));
const root = resolve(here, '..', '..', '..');
const arg = (k, d) => (process.argv.find((a) => a.startsWith(`--${k}=`)) ?? `--${k}=${d}`).slice(k.length + 3);
const out = resolve(arg('out', join(root, 'godot', 'assets', 'sfx', 'dangers', 'playthings')));
const ffmpeg = process.env.FFMPEG || 'ffmpeg';
const RATE = 22050;
const TAU = Math.PI * 2;
const buf = (s) => new Float32Array(Math.round(s * RATE));
const smooth = (a, b, x) => { const t = Math.min(1, Math.max(0, (x - a) / (b - a))); return t * t * (3 - 2 * t); };

// mulberry32, the game's own generator (sim/rng.gd), seeded per sound.
function rng(seed) {
  let a = seed >>> 0;
  return () => {
    a = (a + 0x6d2b79f5) >>> 0;
    let t = Math.imul(a ^ (a >>> 15), 1 | a);
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

// Struck at `at` seconds into `a` (round its end when `ring`): modes [Hz, how strong, how fast it dies (1/s)], a short
// rap of noise with them (`rap`, dying at 900 a second), a millisecond and a half to begin.
function strike(a, at, modes, gain, rap, r, ring = false) {
  const s = Math.round(at * RATE), long = Math.min(ring ? a.length : a.length - s, Math.round(1.4 * RATE));
  for (let i = 0; i < long; i++) {
    const t = i / RATE;
    let v = (r() * 2 - 1) * rap * Math.exp(-t * 900);
    for (const [hz, amp, die] of modes) v += amp * Math.sin(TAU * hz * t) * Math.exp(-t * die);
    a[(s + i) % a.length] += v * gain * smooth(0, 0.0015, t);
  }
}

const fade = (a, from) => { for (let i = 0; i < a.length; i++) a[i] *= 1 - smooth(from, a.length / RATE, i / RATE); return a; };

const TOOTH = [[236, 1, 34], [412, 0.9, 40], [688, 0.6, 55], [1120, 0.35, 80]];
// The key's teeth are duller than that: the music box that says who is coming lives between 800 and 2000 Hz, and must
// be heard through nine seconds of winding.
const DULL = [[222, 1, 26], [334, 0.9, 30], [446, 0.8, 34], [548, 0.35, 45]];

// Written round a ring: a tooth's ring runs over the end into the beginning, and the groan closes on itself.
function wind(r) {
  const long = 1.2, a = buf(long), n = a.length;
  for (let k = 0; k < 6; k++) {
    const at = k * 0.2, by = 1 + 0.04 * (k % 3);
    const modes = DULL.map(([hz, amp, die]) => [hz * by, amp, die]);
    strike(a, at, modes, 0.62, 0.03, r, true);
    strike(a, at + 0.062, modes.map(([hz, amp, die]) => [hz * 1.12, amp, die]), 1, 0.03, r, true);
  }
  for (let i = 0; i < n; i++) {
    const t = i / RATE, swell = 0.55 + 0.45 * Math.sin((TAU * 2.5 * t) / long * 2);
    // Whole turns in the loop: 180, 360 and 541 of them a loop (150 to 450 Hz), rough at 30 a second.
    const rough = 0.6 + 0.4 * Math.sin((TAU * 36 * t) / long);
    let v = 0;
    for (const [k, amp] of [[180, 1], [360, 0.8], [541, 0.3]]) v += amp * Math.sin((TAU * k * t) / long + 1.5 * Math.sin((TAU * 5 * t) / long));
    a[i] += 0.16 * v * swell * rough;
  }
  return a;
}

function letGo(r) {
  const a = buf(0.55);
  strike(a, 0, TOOTH, 1, 0.3, r);
  strike(a, 0.07, TOOTH.map(([hz, amp, die]) => [hz * 0.8, amp, die]), 0.8, 0.2, r);
  let p = 0;
  for (let i = 0; i < a.length; i++) {
    const t = i / RATE;
    p += (TAU * (210 + 230 * Math.exp(-t * 9))) / RATE;
    a[i] += 0.5 * (Math.sin(p) + 0.5 * Math.sin(2 * p)) * smooth(0.06, 0.1, t) * Math.exp(-t * 8);
  }
  return fade(a, 0.4);
}

// A flat bar's own modes: 1, 2.76 and 5.4 times the note.
const bars = (hz, die) => [[hz, 1, die], [hz * 2.756, 0.3, die * 3], [hz * 5.404, 0.1, die * 8]];

function bar(r) {
  const a = buf(0.8);
  strike(a, 0, [...bars(784, 5.5), [430, 0.35, 45]], 1, 0.12, r);
  return fade(a, 0.55);
}

function wrong(r) {
  const a = buf(0.6);
  [392, 466, 554, 659].forEach((hz, i) => strike(a, 0.012 * i, bars(hz * (1 + 0.03 * (i % 2)), 13), 0.8, 0.2, r));
  strike(a, 0.17, [[205, 1, 26], [290, 0.8, 30], [417, 0.4, 40]], 1.1, 0.2, r);
  return fade(a, 0.45);
}

function tick(r) {
  const a = buf(0.22);
  strike(a, 0, [[520, 1, 38], [905, 0.7, 50], [1480, 0.4, 75], [2650, 0.15, 120]], 1, 0.3, r);
  return fade(a, 0.15);
}

function clatter(r) {
  const a = buf(0.95);
  let at = 0, gap = 0.21, gain = 1;
  for (let k = 0; k < 9 && at < 0.8; k++) {
    const by = 1 + 0.05 * (r() - 0.5);
    strike(a, at, [[455 * by, 1, 24], [742 * by, 0.8, 28], [1230 * by, 0.6, 32], [2140 * by, 0.4, 45], [3300 * by, 0.15, 60]], gain, 0.35, r);
    at += gap; gap *= 0.72; gain *= 0.8;
  }
  return fade(a, 0.75);
}

function bell(r) {
  const a = buf(1.5);
  const brass = [[587, 0.5, 4], [1174, 1, 4.5], [1396, 0.45, 5.5], [1760, 0.45, 7], [2349, 0.4, 8], [3520, 0.15, 14]];
  [[0, 0.8], [0.13, 1], [0.26, 0.85]].forEach(([at, gain]) => strike(a, at, brass, gain, 0.1, r));
  return fade(a, 1.0);
}

// ---- levels: the game's own simple loudness (client/dangers/kind_view.gd measure: the RMS of the part over -50 dBFS) ----
function loud(a) {
  let sum = 0, n = 0;
  for (const v of a) if (Math.abs(v) >= 10 ** (-50 / 20)) { sum += v * v; n++; }
  return 10 * Math.log10(sum / Math.max(1, n));
}

// To `target` dBFS, peaks held under -4 dBFS by a soft knee: several of them sound at one toy at once.
function level(a, target) {
  const top = 10 ** (-4 / 20), knee = top * 0.7;
  const soft = (v) => { const m = Math.abs(v); return m <= knee ? v : Math.sign(v) * (knee + (top - knee) * Math.tanh((m - knee) / (top - knee))); };
  let gain = 1, b = a;
  for (let k = 0; k < 24; k++) {
    b = a.map((v) => soft(v * gain));
    const off = target - loud(b);
    if (Math.abs(off) < 0.02) break;
    gain *= 10 ** (off / 20);
  }
  return b;
}

function wav(a) {
  const d = Buffer.alloc(44 + a.length * 2);
  d.write('RIFF', 0); d.writeUInt32LE(36 + a.length * 2, 4); d.write('WAVEfmt ', 8); d.writeUInt32LE(16, 16);
  d.writeUInt16LE(1, 20); d.writeUInt16LE(1, 22); d.writeUInt32LE(RATE, 24); d.writeUInt32LE(RATE * 2, 28);
  d.writeUInt16LE(2, 32); d.writeUInt16LE(16, 34); d.write('data', 36); d.writeUInt32LE(a.length * 2, 40);
  for (let i = 0; i < a.length; i++) d.writeInt16LE(Math.round(Math.max(-1, Math.min(1, a[i])) * 32767), 44 + i * 2);
  return d;
}

const SOUNDS = {
  wind: [wind, -21.5], let_go: [letGo, -21], bar: [bar, -22.5], wrong: [wrong, -21],
  tick: [tick, -19.5], clatter: [clatter, -21], bell: [bell, -22.5],
};

mkdirSync(out, { recursive: true });
const tmp = mkdtempSync(join(tmpdir(), 'playthings-'));
let total = 0, seed = 211;
for (const [name, [make, target]] of Object.entries(SOUNDS)) {
  const a = level(make(rng(seed++)), target);
  const w = join(tmp, `${name}.wav`), o = join(out, `playthings_${name}.ogg`);
  writeFileSync(w, wav(a));
  const r = spawnSync(ffmpeg, ['-hide_banner', '-nostats', '-loglevel', 'error', '-y', '-i', w, '-ac', '1', '-c:a', 'libvorbis', '-q:a', '5', '-map_metadata', '-1', '-fflags', '+bitexact', '-flags:a', '+bitexact', o], { encoding: 'utf8' });
  if (r.error || r.status !== 0) throw new Error(`ffmpeg failed for ${o}: ${r.error?.message ?? r.stderr}`);
  const size = statSync(o).size;
  total += size;
  console.log(`playthings_${name}.ogg  ${(a.length / RATE).toFixed(2)} s  ${(size / 1024).toFixed(1)} KB  loudness ${loud(a).toFixed(1)} dBFS  peak ${(20 * Math.log10(a.reduce((m, v) => Math.max(m, Math.abs(v)), 0))).toFixed(1)}`);
}
rmSync(tmp, { recursive: true, force: true });
console.log(`total ${(total / 1024).toFixed(1)} KB in ${out}`);
