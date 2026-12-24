// Rebuilds the standpipes' eleven sounds (godot/assets/sfx/dangers/standpipes/*.ogg) from nothing: every sample is
// arithmetic on a seeded generator, so the same files come out every time. No recording, no service.
//   node assets_src/sfx/dangers/standpipes.mjs [--out=<folder>]
// ffmpeg (on PATH, or FFMPEG) only encodes the finished samples to mono Ogg Vorbis (quality 5).
//
//   standpipe_low, _middle, _high   a tap tried: a soft note in the pipe, breath over a bottle, with a little water in it.
//   standpipe_whistle_low (and the other two)  a valve opened: the pipe's own note as a steam whistle, long.
//   standpipe_shriek_0 to _2        a wrong valve: each pipe a sour, wavering chord of its own. They are the pipes' places,
//                                   not their notes, so nothing is told by them.
//   standpipe_knock                 a shut pipe settling: two dull knocks. One file for all three, off all three notes.
//   standpipe_run                   3 s loop: water running out of an open pipe, soft. One file for all three.
import { spawnSync } from 'node:child_process';
import { mkdirSync, writeFileSync, rmSync, statSync, mkdtempSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { tmpdir } from 'node:os';
import { fileURLToPath } from 'node:url';

const here = dirname(fileURLToPath(import.meta.url));
const root = resolve(here, '..', '..', '..');
const arg = (k, d) => (process.argv.find((a) => a.startsWith(`--${k}=`)) ?? `--${k}=${d}`).slice(k.length + 3);
const out = resolve(arg('out', join(root, 'godot', 'assets', 'sfx', 'dangers', 'standpipes')));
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

// A two-pole resonance.
function reso() {
  let y1 = 0, y2 = 0;
  return (x, hz, q) => {
    const r = Math.exp((-Math.PI * hz) / q / RATE);
    const y = x * (1 - r) + 2 * r * Math.cos((TAU * hz) / RATE) * y1 - r * r * y2;
    y2 = y1; y1 = y;
    return y;
  };
}

// The three notes (Hz), each a sixth over the one before.
const HZ = [174.6, 293.7, 493.9];
const SHRIEK_S = 1.6;   // sim/dangers/standpipes.gd SHRIEK

function note(hz, r) {
  const a = buf(1.3), air = reso();
  for (let i = 0; i < a.length; i++) {
    const t = i / RATE, w = TAU * hz * t;
    const v = Math.sin(w) + 0.35 * Math.sin(2 * w) + 0.16 * Math.sin(3 * w) + 0.9 * air(r() * 2 - 1, hz * 2, 6);
    a[i] = v * smooth(0, 0.05, t) * Math.exp(-1.6 * t) * (1 - smooth(1.1, 1.3, t));
  }
  return a;
}

function whistle(hz, r) {
  const long = 2.6, a = buf(long), air = reso();
  let p = 0;
  for (let i = 0; i < a.length; i++) {
    const t = i / RATE;
    p += (TAU * hz * (0.94 + 0.06 * smooth(0, 0.18, t) - 0.05 * smooth(long - 0.5, long, t) + 0.004 * Math.sin(TAU * 5.5 * t))) / RATE;
    const v = Math.sin(p) + 0.7 * Math.sin(2 * p) + 0.45 * Math.sin(3 * p) + 0.3 * Math.sin(4 * p) + 0.12 * Math.sin(6 * p);
    a[i] = (v + 1.6 * air(r() * 2 - 1, hz * 4, 3)) * smooth(0, 0.12, t) * (1 - smooth(long - 0.55, long, t));
  }
  return a;
}

function shriek(k, r) {
  const long = SHRIEK_S, a = buf(long), air = reso(), hz = 830 * [1, 1.06, 0.91][k];
  let p1 = 0, p2 = 0;
  for (let i = 0; i < a.length; i++) {
    const t = i / RATE;
    const bend = 1 + 0.1 * smooth(0, 0.15, t) - 0.35 * smooth(long * 0.6, long, t) + 0.02 * Math.sin(TAU * 13 * t);
    p1 += (TAU * hz * bend) / RATE;
    p2 += (TAU * hz * 1.41 * bend) / RATE;
    const v = Math.sin(p1) + 0.5 * Math.sin(2 * p1) + 0.8 * Math.sin(p2) + 2.2 * air(r() * 2 - 1, hz * 2.5, 2);
    a[i] = v * smooth(0, 0.03, t) * (1 - smooth(long - 0.35, long, t));
  }
  return a;
}

// Iron struck through mud: a few low modes that are no note's, gone in a tenth of a second or two, and a second, softer.
function knock(r) {
  const a = buf(0.75);
  for (const [at, gain] of [[0, 1], [0.21, 0.55]]) {
    const s = Math.round(at * RATE);
    for (let i = 0; s + i < a.length; i++) {
      const t = i / RATE;
      let v = (r() * 2 - 1) * 0.35 * Math.exp(-t * 260);
      for (const [hz, amp, decay] of [[97, 1, 15], [139, 0.75, 19], [223, 0.4, 28], [387, 0.18, 45], [611, 0.08, 70]]) v += amp * Math.sin(TAU * hz * t) * Math.exp(-t * decay);
      a[s + i] += v * gain * smooth(0, 0.002, t);
    }
  }
  for (let i = 0; i < a.length; i++) a[i] *= 1 - smooth(0.6, 0.75, i / RATE);
  return a;
}

// Written round a ring: the filters run once round before the round that is kept, and the slow swells fit it.
function running(r) {
  const long = 3, n = Math.round(long * RATE), a = new Float32Array(n), air = new Float32Array(n);
  for (let i = 0; i < n; i++) air[i] = r() * 2 - 1;
  const lo = reso(), mid = reso(), hi = reso();
  for (let i = 0; i < 2 * n; i++) {
    const j = i % n, t = j / RATE, x = air[j];
    const gurgle = 1 + 0.35 * Math.sin((TAU * 7 * t) / long) * Math.sin((TAU * 19 * t) / long) + 0.2 * Math.sin((TAU * 31 * t) / long);
    const v = lo(x, 420, 1.2) * 1.2 * gurgle + mid(x, 1150, 1.5) * 1.1 + hi(x, 2700, 1.2) * 0.5;
    if (i >= n) a[j] = v;
  }
  return a;
}

// ---- levels: the game's own simple loudness (client/dangers/kind_view.gd measure: the RMS of the part over -50 dBFS) ----
function loud(a) {
  let sum = 0, n = 0;
  for (const v of a) if (Math.abs(v) >= 10 ** (-50 / 20)) { sum += v * v; n++; }
  return 10 * Math.log10(sum / Math.max(1, n));
}

// To `target` dBFS, peaks held under -2 dBFS by a soft knee.
function level(a, target) {
  const top = 10 ** (-2 / 20), knee = top * 0.7;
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

// [how it is made, its loudness]. The voice is -16.1: a note 4.4 under it, a whistle and a shriek 3.5, a knock 6.5, the
// water 8.4.
const SOUNDS = {};
['low', 'middle', 'high'].forEach((k, i) => { SOUNDS[k] = [(r) => note(HZ[i], r), -20.5]; });
['low', 'middle', 'high'].forEach((k, i) => { SOUNDS[`whistle_${k}`] = [(r) => whistle(HZ[i], r), -19.6]; });
[0, 1, 2].forEach((k) => { SOUNDS[`shriek_${k}`] = [(r) => shriek(k, r), -19.6]; });
SOUNDS.knock = [knock, -22.6];
SOUNDS.run = [running, -24.5];

mkdirSync(out, { recursive: true });
const tmp = mkdtempSync(join(tmpdir(), 'standpipes-'));
let total = 0, seed = 71;
for (const [name, [make, target]] of Object.entries(SOUNDS)) {
  const a = level(make(rng(seed++)), target);
  const w = join(tmp, `${name}.wav`), o = join(out, `standpipe_${name}.ogg`);
  writeFileSync(w, wav(a));
  const r = spawnSync(ffmpeg, ['-hide_banner', '-nostats', '-loglevel', 'error', '-y', '-i', w, '-ac', '1', '-c:a', 'libvorbis', '-q:a', '5', '-map_metadata', '-1', '-fflags', '+bitexact', '-flags:a', '+bitexact', o], { encoding: 'utf8' });
  if (r.error || r.status !== 0) throw new Error(`ffmpeg failed for ${o}: ${r.error?.message ?? r.stderr}`);
  const size = statSync(o).size;
  total += size;
  console.log(`standpipe_${name}.ogg  ${(a.length / RATE).toFixed(2)} s  ${(size / 1024).toFixed(1)} KB  loudness ${loud(a).toFixed(1)} dBFS  peak ${(20 * Math.log10(a.reduce((m, v) => Math.max(m, Math.abs(v)), 0))).toFixed(1)}`);
}
rmSync(tmp, { recursive: true, force: true });
console.log(`total ${(total / 1024).toFixed(1)} KB in ${out}`);
