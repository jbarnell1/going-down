// Rebuilds THE PAYROLL's sounds (godot/assets/sfx/recreation/payroll/*.wav) from nothing: every sample is arithmetic
// here (sines, a seeded noise, one-pole filters), written straight to 16-bit WAV. Nothing is downloaded, no tool or
// service is used, and there is no voice.
//   node assets_src/sfx/recreation/payroll.mjs [--out=<folder>]
//
// The machine is a company payroll counter: a steel cabinet with three drums on one shaft and a brass lever.
//   lever.wav    the lever pulled: a long ratchet of pawl clicks down its quadrant and the spring's thunk (0.7 s).
//   spin.wav     the drums turning, looped while any reel spins: a dry clatter of the drums' detent teeth over a
//                low gear rumble (0.48 s, seamless: every tone is a whole number of cycles in the loop, the clicks
//                are laid round a ring).
//   stop.wav     one drum caught by its brake: a hard clunk and a short ring of the steel (0.3 s).
//   pay.wav      a small pay: a few coins dropping into the steel tray and the counter's two-tone bell (1.2 s).
//   big.wav      a big pay (6 for 1 or more): the pour cut short and the bell struck twice (1.5 s).
//   top.wav      the rare top line: a long run of coins pouring into the tray and the bell struck again and again (3 s).
//   nothing.wav  nothing: a dull flat buzz of the solenoid and a soft click as the drums lock (0.45 s).
// Loudness: each file is scaled so the base's simple loudness (client/dangers/kind_view.gd measure(): the RMS of
// the samples above -50 dBFS) sits in the middle of the effect band (kind_view.gd BANDS, V-6 against the voice);
// sample peaks never over -1.5 dBFS. The game plays each at Sfx.BASE_DB (client/recreation/payroll_view.gd).
// Prints each file's loudness, peak and size.
import { mkdirSync, statSync, writeFileSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const here = dirname(fileURLToPath(import.meta.url));
const root = resolve(here, '..', '..', '..');
const arg = (k, d) => (process.argv.find((a) => a.startsWith(`--${k}=`)) ?? `--${k}=${d}`).slice(k.length + 3);
const out = resolve(arg('out', join(root, 'godot', 'assets', 'sfx', 'recreation', 'payroll')));
const SR = 22050;
const TAU = Math.PI * 2;

// A small seeded generator (mulberry32), so every rebuild makes the same samples.
function rng(seed) {
  let a = seed >>> 0;
  return () => {
    a = (a + 0x6d2b79f5) >>> 0;
    let t = a;
    t = Math.imul(t ^ (t >>> 15), t | 1);
    t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}
const n = (s) => Math.max(1, Math.round(s * SR));

function lowpass(x, hz) {
  const k = 1 - Math.exp((-TAU * hz) / SR);
  const y = new Float64Array(x.length);
  let s = 0;
  for (let i = 0; i < x.length; i++) { s += k * (x[i] - s); y[i] = s; }
  return y;
}
function highpass(x, hz) {
  const l = lowpass(x, hz);
  return x.map((v, i) => v - l[i]);
}
const band = (x, lo, hi) => lowpass(highpass(x, lo), hi);

// Adds src into dst at sample `at` (wrapping round the end when `ring`).
function mix(dst, src, at, gain = 1, ring = false) {
  for (let i = 0; i < src.length; i++) {
    let j = at + i;
    if (j >= dst.length) { if (!ring) break; j %= dst.length; }
    if (j >= 0) dst[j] += src[i] * gain;
  }
}

// A metal click: a noise tick through a band, decaying fast. `hz` the band's middle.
function click(r, hz, secs = 0.012, width = 0.5) {
  const b = new Float64Array(n(secs));
  for (let i = 0; i < b.length; i++) b[i] = (r() * 2 - 1) * Math.exp((-i / b.length) * 6);
  return band(b, hz * (1 - width), hz * (1 + width));
}

// A struck steel or bell tone: partials with their own decays.
function strike(partials, secs) {
  const b = new Float64Array(n(secs));
  for (const [f, g, d] of partials) {
    for (let i = 0; i < b.length; i++) b[i] += g * Math.sin((TAU * f * i) / SR) * Math.exp(-i / (d * SR));
  }
  return b;
}

// A low thunk: a falling sine with a noise knock.
function thunk(r, f0, secs) {
  const b = new Float64Array(n(secs));
  let ph = 0;
  for (let i = 0; i < b.length; i++) {
    const t = i / b.length;
    ph += (f0 * (1 - 0.45 * t)) / SR;
    b[i] = Math.sin(TAU * ph) * Math.exp(-t * 7) + (r() * 2 - 1) * 0.35 * Math.exp(-t * 30);
  }
  return lowpass(b, 900);
}

// One coin landing in a steel tray: a bright clink (inharmonic) and a small rattle.
function coin(r) {
  const f = 2600 + r() * 1400;
  const b = strike([[f, 0.5, 0.05], [f * 1.48, 0.3, 0.035], [f * 2.31, 0.2, 0.02]], 0.18);
  mix(b, click(r, 3800, 0.01, 0.6), 0, 0.6);
  mix(b, click(r, 3000, 0.008, 0.5), n(0.03 + r() * 0.03), 0.3);
  return b;
}

// The counter's bell: two notes a fourth apart, struck together.
function bell(r) {
  return strike([[1318, 0.45, 0.35], [1760, 0.35, 0.3], [3520, 0.08, 0.08], [2637, 0.1, 0.15]], 0.9);
}

function lever() {
  const r = rng(301);
  const b = new Float64Array(n(0.7));
  // Pawl clicks down the quadrant, quickening, then the spring's thunk and the arm's rattle.
  let t = 0.02;
  let gap = 0.055;
  for (let k = 0; k < 9; k++) {
    mix(b, click(r, 2200 + r() * 400, 0.014, 0.45), n(t), 0.9);
    t += gap;
    gap *= 0.88;
  }
  mix(b, thunk(r, 140, 0.3), n(t + 0.02), 1.1);
  mix(b, strike([[620, 0.25, 0.08], [1490, 0.12, 0.05]], 0.25), n(t + 0.02), 0.6);
  return b;
}

function spin() {
  const r = rng(302);
  const L = n(0.48);
  const b = new Float64Array(L);
  // A low rumble: tones that close round the loop (whole cycles in 0.48 s: multiples of 1/0.48 Hz).
  const base = 1 / 0.48;
  for (const [k, g] of [[48, 0.12], [96, 0.07], [150, 0.04]]) {
    for (let i = 0; i < L; i++) b[i] += g * Math.sin((TAU * k * base * i) / SR);
  }
  // The detent teeth: three drums, each ticking about every 30 ms, laid round the ring.
  for (let d = 0; d < 3; d++) {
    const step = 0.03 + d * 0.004;
    for (let t = r() * step; t < 0.48; t += step) mix(b, click(r, 1700 + d * 500 + r() * 300, 0.008, 0.5), n(t), 0.55 + r() * 0.3, true);
  }
  return b;
}

function stop() {
  const r = rng(303);
  const b = new Float64Array(n(0.3));
  mix(b, thunk(r, 180, 0.22), 0, 1.0);
  mix(b, click(r, 2600, 0.016, 0.5), 0, 0.9);
  mix(b, strike([[880, 0.18, 0.06], [2110, 0.08, 0.03]], 0.25), 0, 0.7);
  return b;
}

function pay() {
  const r = rng(304);
  const b = new Float64Array(n(1.2));
  let t = 0.02;
  for (let k = 0; k < 5; k++) { mix(b, coin(r), n(t), 0.8); t += 0.07 + r() * 0.05; }
  mix(b, bell(r), n(0.18), 0.8);
  return b;
}

function top() {
  const r = rng(305);
  const b = new Float64Array(n(3.0));
  // A pour: the coins come thick, then thin out.
  let t = 0.02;
  while (t < 2.5) { mix(b, coin(r), n(t), 0.7); t += 0.025 + (t / 2.5) * 0.06 + r() * 0.02; }
  for (const at of [0.1, 0.7, 1.3, 1.9]) mix(b, bell(r), n(at), 0.75);
  return b;
}

// G2F (the style judge): a big pay (any line paying 6 for 1 or more, short of the top line): the top's pour cut to
// 1.2 s with two strokes of the bell, about V-4, so a big win is heard as bigger than a small one.
function big() {
  const r = rng(307);
  const b = new Float64Array(n(1.5));
  let t = 0.02;
  while (t < 1.2) { mix(b, coin(r), n(t), 0.7); t += 0.03 + (t / 1.2) * 0.05 + r() * 0.02; }
  for (const at of [0.1, 0.65]) mix(b, bell(r), n(at), 0.75);
  return b;
}

function nothing() {
  const r = rng(306);
  const b = new Float64Array(n(0.45));
  // The solenoid's flat buzz: a square-ish 110 Hz, low-passed, short.
  for (let i = 0; i < n(0.3); i++) {
    const s = Math.sin((TAU * 110 * i) / SR);
    b[i] = 0.4 * Math.sign(s) * Math.min(1, i / n(0.01)) * Math.exp((-i / n(0.3)) * 2.5);
  }
  const buzz = lowpass(b, 700);
  for (let i = 0; i < b.length; i++) b[i] = buzz[i];
  mix(b, click(r, 1900, 0.012, 0.4), n(0.32), 0.6);
  return b;
}

function loudness(s) {
  const floor = Math.pow(10, -50 / 20);
  let sum = 0;
  let k = 0;
  for (const v of s) if (Math.abs(v) >= floor) { sum += v * v; k++; }
  return k ? 10 * Math.log10(sum / k) : -Infinity;
}
function peakDb(s) {
  let p = 0;
  for (const v of s) p = Math.max(p, Math.abs(v));
  return 20 * Math.log10(p);
}
const PEAK = -1.5;
function level(samples, target) {
  let s = samples;
  for (let pass = 0; pass < 3; pass++) {
    const g = Math.min(Math.pow(10, (target - loudness(s)) / 20), Math.pow(10, (PEAK - peakDb(s)) / 20));
    s = s.map((v) => v * g);
  }
  return s;
}

function wav(samples) {
  const b = Buffer.alloc(44 + samples.length * 2);
  b.write('RIFF', 0);
  b.writeUInt32LE(36 + samples.length * 2, 4);
  b.write('WAVEfmt ', 8);
  b.writeUInt32LE(16, 16);
  b.writeUInt16LE(1, 20);
  b.writeUInt16LE(1, 22);
  b.writeUInt32LE(SR, 24);
  b.writeUInt32LE(SR * 2, 28);
  b.writeUInt16LE(2, 32);
  b.writeUInt16LE(16, 34);
  b.write('data', 36);
  b.writeUInt32LE(samples.length * 2, 40);
  for (let i = 0; i < samples.length; i++) b.writeInt16LE(Math.round(Math.max(-1, Math.min(1, samples[i])) * 32767), 44 + i * 2);
  return b;
}

// [name, maker, target loudness dBFS]: every file inside kind_view.gd BANDS.effect (-25.1 .. -19.1), set so that in
// EBU R128 terms (ffmpeg ebur128) each sits under the elevator voice files (-16.1 LUFS) as godot/assets/sfx/MIX.md
// asks: the lever and a pay about V-6 (Effects), the drums' clatter and the nothing quieter, the rare top line about
// V-3 so it carries down the corridor and never reaches the voice. The bells and coins weigh more in R128's
// K-weighting than in the plain RMS, so their RMS targets sit lower.
const SOUNDS = [
  ['lever', lever, -19.6],
  ['spin', spin, -23.6],
  ['stop', stop, -19.6],
  ['pay', pay, -25.0],
  ['big', big, -22.6],
  ['top', top, -21.6],
  ['nothing', nothing, -22.1],
];

mkdirSync(out, { recursive: true });
for (const [name, make, target] of SOUNDS) {
  const s = level(Array.from(make()), target);
  const dst = join(out, `${name}.wav`);
  writeFileSync(dst, wav(s));
  console.log(`${name}.wav  ${statSync(dst).size} bytes  effect: loudness ${loudness(s).toFixed(1)} dBFS (target ${target}), peak ${peakDb(s).toFixed(1)} dBFS`);
}
