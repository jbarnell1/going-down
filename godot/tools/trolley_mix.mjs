// The Orderly's trolley before and after it was made quiet, measured at 1, 8 and 20 m, in the clear and through a wall,
// and one approach written as a WAV to listen to. Runs tools/trolley_mix.gd headless; needs ffmpeg.
// Usage: node godot/tools/trolley_mix.mjs [--out=<folder>]   (GODOT = the engine; the WAV goes to out/ by default)
import { spawnSync } from 'node:child_process';
import { mkdirSync, mkdtempSync, readFileSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const project = resolve(dirname(fileURLToPath(import.meta.url)), '..');
const outDir = resolve((process.argv.find((a) => a.startsWith('--out=')) ?? `--out=${join(project, '..', 'out')}`).slice(6));
const godot = process.env.GODOT;
if (!godot) { console.error('set GODOT to the engine'); process.exit(2); }
mkdirSync(outDir, { recursive: true });
const dir = mkdtempSync(join(tmpdir(), 'trolleymix-'));
const run = spawnSync(godot, ['--headless', '--path', project, '-s', 'res://tools/trolley_mix.gd', '--', dir], { encoding: 'utf8', timeout: 600000 });
const said = `${run.stdout ?? ''}${run.stderr ?? ''}`;
if (run.status !== 0 || /SCRIPT ERROR|Parse Error/.test(said)) { console.log(said.slice(-3000)); process.exit(1); }
const { rate, marks } = JSON.parse(readFileSync(join(dir, 'marks.json'), 'utf8'));
const raw = (n) => ['-f', 'f32le', '-ar', String(rate), '-ac', '2', '-i', join(dir, `${n}.f32`)];

function meter(n) {
  const txt = spawnSync('ffmpeg', ['-hide_banner', '-nostats', ...raw(n), '-af', 'ebur128', '-f', 'null', '-'], { encoding: 'utf8', maxBuffer: 256 << 20 }).stderr;
  const M = [...txt.matchAll(/ M:\s*(-?[\d.]+|-inf|nan)/g)].map((m) => Math.max(-70, parseFloat(m[1]) || -70)).slice(4);
  const I = parseFloat(/I:\s+(-?[\d.]+)/.exec(txt.slice(txt.lastIndexOf('Summary:')))[1]);
  const sorted = [...M].sort((a, b) => a - b);
  return { I, max: sorted.at(-1), median: sorted[sorted.length >> 1], M };
}
const f = (x) => x.toFixed(1);
const hum = meter('hum');
console.log(`the Clinic's hum: ${f(hum.I)} LUFS`);
let ok = true;
for (const where of ['open', 'wall']) {
  for (const d of [1, 8, 20]) {
    const a = meter(`old_${where}_${d}`);
    const b = meter(`new_${where}_${d}`);
    const loud = b.M.filter((m) => m > b.max - 12).length / b.M.length;
    console.log(`${where} ${d} m: before I ${f(a.I)}, loudest ${f(a.max)}, middle ${f(a.median)}; after I ${f(b.I)}, loudest ${f(b.max)}, middle ${f(b.median)} (LUFS); sounding ${Math.round(loud * 100)} % of the time; a cue ${f(b.max - hum.I)} LU against the hum`);
    ok &&= b.I <= a.I - 6 && b.median <= a.median - 15;
  }
}
const wav = join(outDir, 'orderly-approach.wav');
spawnSync('ffmpeg', ['-v', 'error', '-y', ...raw('approach'), '-c:a', 'pcm_s16le', wav]);
const log = marks.approach;
const cues = log.filter((r) => r[4]);
const sight = log.find((r) => r[1] > 0 && !r[2]);
console.log(`the approach: cues at ${cues.map((r) => `${f(r[0])} s (${f(r[3])} m${r[2] ? ', through a wall' : ''})`).join(', ')}; first in the open at ${sight ? `${f(sight[0])} s, ${f(sight[3])} m` : 'no time'}; stands at ${f((log.find((r) => !r[5]) ?? log.at(-1))[0])} s`);
console.log(wav);
rmSync(dir, { recursive: true, force: true });
console.log(ok ? 'PASS quieter, and quiet for long' : 'FAIL not quieter');
process.exit(ok ? 0 : 1);
