// Rebuilds the lift terminal's four sounds (godot/assets/sfx/terminal/*.ogg, K2) from nothing: every sample is
// arithmetic on a seeded generator, so the same files come out every time. No recording, no service, no voice.
//   node assets_src/sfx/terminal/terminal.mjs [--out=<folder>]
// ffmpeg (on PATH, or FFMPEG) only encodes the finished samples to mono Ogg Vorbis (quality 5).
//
//   terminal_hum     6 s loop: the car held in the shaft: the motor's brake humming at mains pitch, a faint whine,
//                    the cables ticking now and then. Ambience (ducked under the announcer, never a voice).
//   terminal_chime   1.1 s once: the machine lighting up: one dull two-tone electronic note, falling. Not a fanfare.
//   terminal_coins   1.7 s once: the coin counter adding up: a counter wheel ticking fast, coins dropping into a tray,
//                    a clunk at the end (a contract made).
//   terminal_debit   1.4 s once: the counter running back: slower ticks falling in pitch and a dull thunk (lost).
// The loop is written round a ring (anything past the end comes back in at the start), so it joins cleanly.
import { spawnSync } from 'node:child_process';
import { mkdirSync, writeFileSync, rmSync, statSync, mkdtempSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { tmpdir } from 'node:os';
import { fileURLToPath } from 'node:url';

const here = dirname(fileURLToPath(import.meta.url));
const root = resolve(here, '..', '..', '..');
const arg = (k, d) => (process.argv.find((a) => a.startsWith(`--${k}=`)) ?? `--${k}=${d}`).slice(k.length + 3);
const out = resolve(arg('out', join(root, 'godot', 'assets', 'sfx', 'terminal')));
const ffmpeg = process.env.FFMPEG || 'ffmpeg';
const RATE = 44100;
const TAU = Math.PI * 2;
const len = (s) => Math.round(s * RATE);

// mulberry32, the game's own generator (sim/rng.gd), seeded per sound.
function rng(seed) {
  let a = seed >>> 0;
  const next = () => {
    a = (a + 0x6d2b79f5) >>> 0;
    let t = Math.imul(a ^ (a >>> 15), 1 | a);
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
  next.range = (lo, hi) => lo + (hi - lo) * next();
  return next;
}

// One-pole low-pass in place.
function lowpass(b, f) {
  const k = 1 - Math.exp((-TAU * f) / RATE);
  let y = 0;
  for (let i = 0; i < b.length; i++) { y += k * (b[i] - y); b[i] = y; }
  return b;
}
function mix(dst, src, at, gain, ring) {
  for (let i = 0; i < src.length; i++) {
    let j = at + i;
    if (j >= dst.length) { if (!ring) break; j %= dst.length; }
    dst[j] += src[i] * gain;
  }
}
function normalise(b, peakDb) {
  let peak = 0;
  for (const v of b) peak = Math.max(peak, Math.abs(v));
  const k = peak > 0 ? 10 ** (peakDb / 20) / peak : 1;
  for (let i = 0; i < b.length; i++) b[i] *= k;
  return b;
}
function fadeEnds(b, inS, outS) {
  const a = len(inS);
  const z = len(outS);
  for (let i = 0; i < a && i < b.length; i++) b[i] *= i / a;
  for (let i = 0; i < z && i < b.length; i++) b[b.length - 1 - i] *= i / z;
  return b;
}

// A short metallic tick: a click through two resonances, decaying fast.
function tick(r, f, secs = 0.03, bright = 1) {
  const n = len(secs);
  const b = new Float32Array(n);
  const f2 = f * 2.76;
  for (let i = 0; i < n; i++) {
    const t = i / RATE;
    const e = Math.exp(-t * 160);
    b[i] = (Math.sin(TAU * f * t) * 0.7 + Math.sin(TAU * f2 * t) * 0.3 * bright) * e + (r() * 2 - 1) * Math.exp(-t * 900) * 0.4;
  }
  return b;
}
// A coin landing in a steel tray: a bright inharmonic ring.
function coin(r) {
  const n = len(0.35);
  const b = new Float32Array(n);
  const f = r.range(2400, 3300);
  const parts = [[1, 1], [1.53, 0.5], [2.41, 0.35], [3.9, 0.2]];
  for (let i = 0; i < n; i++) {
    const t = i / RATE;
    let v = 0;
    for (const [m, a] of parts) v += Math.sin(TAU * f * m * t) * a * Math.exp(-t * (14 + m * 6));
    b[i] = v * 0.5 + (r() * 2 - 1) * Math.exp(-t * 600) * 0.3;
  }
  return b;
}
// A dull thunk: a low body knock.
function thunk(r, f = 90, secs = 0.3) {
  const n = len(secs);
  const b = new Float32Array(n);
  for (let i = 0; i < n; i++) {
    const t = i / RATE;
    b[i] = Math.sin(TAU * f * t * (1 - t * 0.6)) * Math.exp(-t * 18) + (r() * 2 - 1) * Math.exp(-t * 200) * 0.25;
  }
  return lowpass(b, 900);
}

function hum() {
  const r = rng(4101);
  const n = len(6);
  const b = new Float32Array(n);
  // Mains hum and its harmonics (whole cycles in 6 s, so the loop joins), a slow beat between two near pitches, and a
  // thin motor whine; all low and steady.
  const tones = [[50, 0.55], [100, 0.4], [150, 0.18], [200, 0.1], [300, 0.05], [49.5, 0.25]];
  for (let i = 0; i < n; i++) {
    const t = i / RATE;
    let v = 0;
    for (const [f, a] of tones) v += Math.sin(TAU * f * t) * a;
    v += Math.sin(TAU * 1240 * t + Math.sin(TAU * (1 / 3) * t) * 0.8) * 0.012;
    b[i] = v;
  }
  // Air in the shaft: soft low noise, made round the ring so the loop joins.
  const air = new Float32Array(n);
  for (let i = 0; i < n; i++) air[i] = r() * 2 - 1;
  lowpass(lowpass(air, 300), 300);
  for (let i = 0; i < len(0.05); i++) air[i] *= i / len(0.05);
  mix(b, air, 0, 0.9, true);
  // The cables ticking now and then, far off.
  for (const at of [0.7, 2.3, 2.45, 4.1, 5.2]) mix(b, tick(r, r.range(500, 800), 0.05, 0.4), len(at), 0.12, true);
  return normalise(b, -4);
}

function chime() {
  const r = rng(4102);
  const n = len(1.1);
  const b = new Float32Array(n);
  // Two plain tones, the second a fourth lower, soft attack, like an old office paging tone.
  for (const [f, at, a] of [[784, 0.0, 1], [587, 0.22, 0.9]]) {
    const s = len(at);
    for (let i = s; i < n; i++) {
      const t = (i - s) / RATE;
      const env = Math.min(1, t / 0.012) * Math.exp(-t * 3.2);
      b[i] += (Math.sin(TAU * f * t) + Math.sin(TAU * f * 2 * t) * 0.12 + Math.sin(TAU * f * 3 * t) * 0.04) * env * a;
    }
  }
  // A small relay click as the screen comes on.
  mix(b, tick(r, 1800, 0.02), 0, 0.3, false);
  return fadeEnds(normalise(b, -3), 0.002, 0.1);
}

function coins() {
  const r = rng(4103);
  const n = len(1.7);
  const b = new Float32Array(n);
  // The counter wheel: about 22 ticks a second for 1.2 s, rising a little as it runs.
  let t = 0.02;
  let k = 0;
  while (t < 1.22) {
    mix(b, tick(r, 1500 + k * 6 + r.range(-30, 30)), len(t), 0.55, false);
    t += 1 / 22 + r.range(-0.004, 0.004);
    k++;
  }
  // Coins dropping into the tray among the ticks.
  for (const at of [0.18, 0.41, 0.55, 0.8, 0.97, 1.1]) mix(b, coin(r), len(at), 0.35, false);
  // The counter stops with a clunk.
  mix(b, thunk(r, 120, 0.3), len(1.3), 0.8, false);
  mix(b, tick(r, 900, 0.04), len(1.3), 0.6, false);
  return fadeEnds(normalise(b, -3), 0.002, 0.08);
}

function debit() {
  const r = rng(4104);
  const n = len(1.4);
  const b = new Float32Array(n);
  // The counter running back: slower ticks, falling in pitch and slowing down.
  let t = 0.02;
  let gap = 1 / 16;
  let f = 1500;
  while (t < 1.0) {
    mix(b, tick(r, f + r.range(-20, 20), 0.035, 0.6), len(t), 0.55, false);
    t += gap;
    gap *= 1.06;
    f *= 0.975;
  }
  mix(b, thunk(r, 70, 0.35), len(1.02), 1.0, false);
  return fadeEnds(normalise(b, -3), 0.002, 0.08);
}

function wav(samples) {
  const data = Buffer.alloc(44 + samples.length * 2);
  data.write('RIFF', 0);
  data.writeUInt32LE(36 + samples.length * 2, 4);
  data.write('WAVEfmt ', 8);
  data.writeUInt32LE(16, 16);
  data.writeUInt16LE(1, 20);
  data.writeUInt16LE(1, 22);
  data.writeUInt32LE(RATE, 24);
  data.writeUInt32LE(RATE * 2, 28);
  data.writeUInt16LE(2, 32);
  data.writeUInt16LE(16, 34);
  data.write('data', 36);
  data.writeUInt32LE(samples.length * 2, 40);
  for (let i = 0; i < samples.length; i++) data.writeInt16LE(Math.round(Math.max(-1, Math.min(1, samples[i])) * 32000), 44 + i * 2);
  return data;
}

// ---- loudness (assets/sfx/MIX.md: V = -16.1 LUFS, every sound played at the voice's own -5 dB) ----

// ffmpeg's ebur128 on a file: integrated I, short-term max S, momentary max M, true peak TP.
function loudness(file) {
  const r = spawnSync(ffmpeg, ['-hide_banner', '-nostats', '-loglevel', 'verbose', '-i', file, '-af', 'ebur128=peak=true:framelog=verbose', '-f', 'null', '-'], { encoding: 'utf8', maxBuffer: 64 << 20 });
  if (r.error || r.status !== 0) throw new Error(`ffmpeg ebur128 failed: ${r.error?.message ?? r.stderr.slice(-500)}`);
  let S = -99, M = -99;
  for (const m of r.stderr.matchAll(/M:\s*(-?[\d.]+|-inf)\s+S:\s*(-?[\d.]+|-inf)/g)) {
    M = Math.max(M, Number(m[1]) || -99);
    S = Math.max(S, Number(m[2]) || -99);
  }
  const tail = r.stderr.slice(r.stderr.lastIndexOf('Summary:'));
  const I = Number((tail.match(/I:\s*(-?[\d.]+) LUFS/) || [])[1]);
  const TP = Number((tail.match(/Peak:\s*(-?[\d.]+) dBFS/) || [])[1]);
  return { I, S, M, TP };
}

// A look-ahead peak limiter (2 ms ahead, 80 ms release) holding sample peaks under `ceilDb`, then a fixed gain.
function limit(b, ceilDb) {
  const ceil = 10 ** (ceilDb / 20);
  const ahead = len(0.002);
  const rel = Math.exp(-1 / (0.08 * RATE));
  const need = new Float32Array(b.length);
  for (let i = 0; i < b.length; i++) need[i] = Math.min(1, ceil / Math.max(Math.abs(b[i]), 1e-9));
  // Each sample's gain is the least needed within the look-ahead, eased back up afterwards.
  const out = new Float32Array(b.length);
  let g = 1;
  for (let i = 0; i < b.length; i++) {
    let want = 1;
    for (let j = i; j < Math.min(b.length, i + ahead); j++) want = Math.min(want, need[j]);
    g = want < g ? want : want - (want - g) * rel;
    out[i] = b[i] * Math.min(g, need[i]);
  }
  return out;
}

// [metric, target LUFS]. V = -16.1. The hum is a bed (Ambience, about V-12, ducked under the voice); the chime and the
// two counters are effects at about V-6, well under the voice.
const TARGETS = {
  terminal_hum: ['I', -28.1], terminal_chime: ['I', -22.1], terminal_coins: ['I', -22.1], terminal_debit: ['I', -22.1],
};
const TP_MAX = -1.5;

const SOUNDS = { terminal_hum: hum, terminal_chime: chime, terminal_coins: coins, terminal_debit: debit };
mkdirSync(out, { recursive: true });
const tmp = mkdtempSync(join(tmpdir(), 'terminal-'));
let total = 0;
const encode = (w, o) => {
  const r = spawnSync(ffmpeg, ['-hide_banner', '-nostats', '-loglevel', 'error', '-y', '-i', w, '-ac', '1', '-c:a', 'libvorbis', '-q:a', '5', '-map_metadata', '-1', '-fflags', '+bitexact', '-flags:a', '+bitexact', o], { encoding: 'utf8' });
  if (r.error || r.status !== 0) throw new Error(`ffmpeg failed for ${o}: ${r.error?.message ?? r.stderr}`);
};
for (const [name, make] of Object.entries(SOUNDS)) {
  let s = make();
  const [metric, target] = TARGETS[name];
  const w = join(tmp, `${name}.wav`);
  const o = join(out, `${name}.ogg`);
  let lim = 0;
  for (let round = 0; round < 3; round++) {
    writeFileSync(w, wav(s));
    encode(w, o);
    const m = loudness(o);
    const gain = target - m[metric];
    const peakAfter = m.TP + gain;
    if (Math.abs(gain) < 0.15 && m.TP <= TP_MAX) break;
    if (peakAfter > TP_MAX - 0.3) {
      const before = s.reduce((a, v) => Math.max(a, Math.abs(v)), 0);
      s = limit(s, 20 * Math.log10(before) - (peakAfter - (TP_MAX - 0.5)));
      lim += peakAfter - (TP_MAX - 0.5);
    }
    const k = 10 ** (gain / 20);
    s = s.map((v) => v * k);
  }
  writeFileSync(w, wav(s));
  encode(w, o);
  const m = loudness(o);
  const size = statSync(o).size;
  total += size;
  console.log(`${name}.ogg  ${(s.length / RATE).toFixed(2)} s  ${(size / 1024).toFixed(1)} KB  I ${m.I.toFixed(1)}  S ${m.S.toFixed(1)}  M ${m.M.toFixed(1)}  TP ${m.TP.toFixed(1)}  (${metric} target ${target}; limited ${lim.toFixed(1)} dB)`);
}
rmSync(tmp, { recursive: true, force: true });
console.log(`total ${(total / 1024).toFixed(1)} KB in ${out}`);
