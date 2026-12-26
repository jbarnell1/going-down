// AV7F: films the real game, picture and sound, over its test channel, for review.
//   node godot/tools/film.mjs <exe or engine console exe> --floor=1 --seed=N --out=<dir> --name=<clip>
//     [--seconds=40] [--res=1280x720] [--port=4970] [--route=approach|lift|prison] [--headless]
//     [--engine-arg=<x> (repeatable: passed to the engine, e.g. --engine-arg=--rendering-method --engine-arg=forward_plus)]
// The engine's movie writer records at 24 frames a second (--write-movie, --fixed-fps). The test channel's `film 24`
// makes the game's clock follow those frames and `wait N` steps it, so the same floor, seed and route give the same
// commands on the same frames. A window is opened (run it under the owner's window rules); --headless is a dry run of
// the route with no window and no clip (to try a seed). Routes:
//   approach  the arrival, walk to the resident until it is seen close, look away, look back, withdraw to the lift;
//   lift      the ride and the arrival, standing still;
//   prison    the Prison: walk out of the lift, look round, walk back.
// Writes <out>/<name>.mp4 (H.264 + AAC) and <out>/<name>.json (what was filmed and when things happened, seconds into
// the clip). Needs ffmpeg and ffprobe. Prints `film: N passed, M failed`. The game is always stopped.
import { spawn, spawnSync } from 'node:child_process';
import { connect } from 'node:net';
import { existsSync, mkdirSync, rmSync, writeFileSync } from 'node:fs';
import { resolve, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const FPS = 24;
const project = fileURLToPath(new URL('..', import.meta.url));
const exe = process.argv[2];
const arg = (k, d) => { const a = process.argv.find((x) => x.startsWith(`--${k}=`)); return a ? a.slice(k.length + 3) : d; };
const headless = process.argv.includes('--headless');
const route = arg('route', 'approach');
const floor = route === 'prison' ? 0 : Number(arg('floor', '1'));
const seed = arg('seed', '1');
const seconds = Number(arg('seconds', '40'));
const res = arg('res', '1280x720');
const port = Number(arg('port', '4970'));
const out = resolve(arg('out', 'film-out'));
const name = arg('name', `f${floor}-${route}-${seed}`);
const engineArgs = process.argv.filter((x) => x.startsWith('--engine-arg=')).map((x) => x.slice(13));
if (!exe || !['approach', 'lift', 'prison'].includes(route)) { console.log('usage: node godot/tools/film.mjs <exe> --floor=N --seed=N --out=<dir> --name=<clip> [--route=approach|lift|prison]'); process.exit(2); }
mkdirSync(out, { recursive: true });
const avi = join(out, `${name}.avi`), mp4 = join(out, `${name}.mp4`);
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
let passed = 0, failed = 0;
const check = (ok, what) => { if (ok) passed++; else { failed++; console.log(`  FAIL ${what}`); } return ok; };
const git = (...a) => spawnSync('git', a, { cwd: project, encoding: 'utf8' }).stdout?.trim() ?? '';
const revision = git('rev-parse', '--short', 'HEAD') + (git('status', '--porcelain', '--untracked-files=no', '--', '.') ? ' + uncommitted changes' : '');

const args = [...(/godot.*\.exe$|godot[^/\\]*$/i.test(exe) ? ['--path', project] : []),
  ...(headless ? ['--headless'] : ['--windowed', '--resolution', res, '--position', '40,40', '--write-movie', avi]),
  '--fixed-fps', String(FPS), ...engineArgs, '--', `testport=${port}`, 'name=ANA', `seed=${seed}`, 'music=1'];
const game = spawn(exe, args, { stdio: ['ignore', 'pipe', 'pipe'] });
const log = [];
game.stdout.on('data', (b) => log.push(String(b))); game.stderr.on('data', (b) => log.push(String(b)));
let exited = false;
const gone = new Promise((r) => { game.on('exit', () => { exited = true; r(); }); game.on('error', (e) => { log.push(String(e)); exited = true; r(); }); });
process.on('SIGINT', () => { game.kill(); process.exit(1); });

const events = {};
let start = 0, end = 0, frame = 0, place = '', depth = null, quality = '', renderer = '';
try {
  let sock = null;
  for (let i = 0; i < 300 && !sock && !exited; i++) { sock = await new Promise((r) => { const s = connect(port, '127.0.0.1', () => r(s)); s.on('error', () => r(null)); }); if (!sock) await sleep(100); }
  if (!sock) throw new Error('no test channel');
  let buf = ''; const waiting = [];
  sock.on('data', (d) => { buf += d; let i; while ((i = buf.indexOf('\n')) >= 0) { const l = buf.slice(0, i); buf = buf.slice(i + 1); waiting.shift()?.(l); } });
  sock.on('error', () => {});
  const cmd = (c) => new Promise((r, no) => { const t = setTimeout(() => no(new Error(`no answer to ${c}`)), 60000); waiting.push((l) => { clearTimeout(t); r(l); }); sock.write(c + '\n'); });
  const json = async (c) => { try { return JSON.parse(await cmd(c)); } catch { return {}; } };
  const wait = async (n) => { frame = Number(await cmd(`wait ${n}`)); return frame; };
  if (!(await json(`film ${FPS}`)).fps) throw new Error('this build has no `film` on its test channel');
  await wait(2 * FPS);
  await cmd('ui playtest'); await wait(12);
  const asked = frame;
  await cmd(`ui ${floor}`);
  await cmd('click');
  let w = {};
  for (let i = 0; ; i++) {
    await wait(2);
    w = await json('where');
    if (w.place && w.built >= 0 && w.phase != null && w.phase !== 'arriving' && w.phase !== 'riding') break;
    if (i > 45 * FPS) throw new Error(`the doors never opened (screen ${w.screen}, phase ${w.phase})`);
  }
  place = w.place; depth = w.depth;
  const stats = await json('stats');
  quality = stats.quality ?? '';
  renderer = stats.renderer ?? '';
  const open = frame;
  events.doors_open = open;
  start = route === 'lift' ? asked : Math.max(asked, open - 3 * FPS);
  end = start + Math.round(seconds * FPS);

  const plan = await json('plan');
  const cell = (v) => (Array.isArray(v) ? { level: v[0], x: v[1], y: v[2] } : v);
  let s = await json('state');
  let yaw = (s.client?.yaw ?? 0) * 180 / Math.PI, pitch = 0;
  const CELL = 2, landing = cell(plan.landing);
  let inside = null;
  const towards = (x, z) => Math.atan2(-(x - s.me.x), -(z - s.me.z)) * 180 / Math.PI;
  let aiming = false;
  const face = (perSecond) => { aiming = true; turnTo(towards(resident.x, resident.z), perSecond); };
  const turnTo = (goal, perSecond = 150) => { const d = ((goal - yaw + 540) % 360) - 180; const m = perSecond / FPS; yaw += Math.max(-m, Math.min(m, d * 0.25)); };
  const mark = (k) => { if (events[k] === undefined) events[k] = frame; };
  let stage = 'stand', stageAt = frame, last = null, heading = yaw, resident = null;
  const go = (k) => { stage = k; stageAt = frame; mark(`route_${k}`); };

  while (frame < end) {
    await wait(1);
    if (frame % 3 === 0) {
      s = await json('state');
      const o = s.orderly ?? {};
      // The wheels as this screen's speakers have them (the Orderly's approach loop), not what the rules could say.
      const loops = (await json('sfx state')).loops ?? {};
      if (loops.approach?.playing) mark('resident_first_heard');
      if (headless && frame % FPS === 0) log.push(`TRACE ${((frame - open) / FPS).toFixed(0)} ${stage} me ${s.me?.x?.toFixed(1)},${s.me?.z?.toFixed(1)} L${s.me?.level} ${s.me?.status} o ${o.x?.toFixed(1)},${o.z?.toFixed(1)} L${o.level} d ${o.distance?.toFixed?.(1)} ${o.mode} vis ${o.visible} drawn ${o.drawn} see ${o.seeing} sq ${JSON.stringify(o.squeak)} moving ${o.moving} held ${o.held} pose ${JSON.stringify(o.pose)} loops ${JSON.stringify(loops.approach)} eye ${s.me?.y},${s.me?.eye}\n`);
      const at = o.x !== undefined ? o : null;
      resident = at ? { x: o.x, z: o.z, level: o.level ?? 0, seeing: !!o.seeing, y: o.pose?.y ?? (o.level ?? 0) * 3, distance: o.distance ?? Math.hypot(o.x - s.me.x, o.z - s.me.z) } : null;
      if (o.drawn && o.visible) mark('resident_drawn');
      if (o.seeing) mark('resident_first_seen');
      // The rules' "seen" is generous (a figure a floor up counts through its gallery): close and on this floor.
      if (o.seeing && o.level === s.me?.level && (o.distance ?? 99) < 10) mark('resident_close');
      if (s.client?.caught || (s.me?.status && s.me.status !== 'ok')) mark('caught');
      if (s.me && last && Math.hypot(s.me.x - last.x, s.me.z - last.z) > 0.05) heading = Math.atan2(-(s.me.x - last.x), -(s.me.z - last.z)) * 180 / Math.PI;
      if (s.me) last = { x: s.me.x, z: s.me.z };
    }
    aiming = false;
    const age = (frame - stageAt) / FPS, since = (frame - open) / FPS;
    if (route === 'approach' && s.me) {
      const r = resident;
      if (stage === 'stand') { if (age >= 2) go('approach'); }
      else if (stage === 'approach') {
        if ((frame - stageAt) % FPS === 1) {
          const to = r ? { level: r.level, x: Math.floor(r.x / CELL), y: Math.floor(r.z / CELL) } : cell(plan.entityStart);
          const got = await json(`walkto ${to.level} ${to.x} ${to.y} 3.0`);
          if (headless) log.push(`TRACE walkto ${JSON.stringify(to)} ${JSON.stringify(got)}\n`);
          // No path from inside the car: walk straight out to the landing first.
          if (got.ok !== inside) { inside = !!got.ok; await cmd(got.ok ? 'stopmove' : 'move 1 0 0 0'); }
        }
        if (!inside) heading = towards((landing.x + 0.5) * CELL, (landing.y + 0.5) * CELL);
        if (r && r.seeing) face(); else turnTo(heading);
        if ((r && r.seeing && r.level === s.me.level && r.distance < 10) || since > 18) { await cmd('stopwalk'); await cmd('stopmove'); go('watch'); }
      } else if (stage === 'watch') { if (r) face(); if (age >= 3) go('look_away'); }
      else if (stage === 'look_away') { if (r) turnTo(towards(r.x, r.z) + 180, 200); else turnTo(heading + 180); if (age >= 3) go('look_back'); }
      else if (stage === 'look_back') { if (r) face(200); if (age >= 3) { await cmd(`walkto ${landing.level} ${landing.x} ${landing.y} 2.0`); go('withdraw'); } }
      // Walking back: three seconds watching the way, two looking back (it only moves while nobody looks).
      else if (stage === 'withdraw') { if (r && age % 5 >= 3) face(220); else turnTo(heading, 220); }
    } else if (route === 'prison') {
      if (stage === 'stand') { if (age >= 2) { await cmd('move 1 0 0 0'); go('out'); } }
      else if (stage === 'out') { if (age >= 4) { await cmd('stopmove'); go('look'); } }
      else if (stage === 'look') { yaw += 45 / FPS; if (age >= 8) { await cmd(`walkto ${landing.level} ${landing.x} ${landing.y} 2.0`); go('back'); } }
      else if (stage === 'back') turnTo(heading);
    }
    // Eyes up or down to the resident's chest while facing it (the Clinic's gallery is a floor above).
    const eyeY = (s.me?.y ?? 0) + (s.me?.eye ?? 1.6);
    const up = aiming && resident ? Math.atan2(resident.y + 1.7 - eyeY, Math.max(1, Math.hypot(resident.x - s.me.x, resident.z - s.me.z))) * 180 / Math.PI : 0;
    pitch += (up - pitch) * 0.15;
    if (route !== 'lift') await cmd(`look ${yaw.toFixed(3)} ${pitch.toFixed(3)}`);
  }
  if (!check(depth === floor || (floor === 0 && !!place), `asked for floor ${floor}, saw ${place} depth ${depth}`)) events.wrong_floor = open;
  cmd('quit').catch(() => {});
  await Promise.race([gone, sleep(90000)]);
} catch (e) { check(false, String(e?.message ?? e)); }
finally {
  if (!exited) { game.kill(); await Promise.race([gone, sleep(5000)]); }
}

const text = log.join('');
const errs = text.split(/\r?\n/).filter((l) => /SCRIPT ERROR|null instance/i.test(l));
check(errs.length === 0, `script errors in the game's log: ${errs.slice(0, 4).join(' | ')}`);
const at = (f) => Math.round((f - start) / FPS * 100) / 100;
const times = Object.fromEntries(Object.entries(events).map(([k, f]) => [k, at(f)]));
const info = { revision, floor, place, seed, route, resolution: res, light: quality, renderer, renderer_line: text.split(/\r?\n/).find((l) => / - Using Device/.test(l))?.trim() ?? null, engine_args: engineArgs, players: 1, seconds, fps: FPS, events: times };

if (!headless && end > start) {
  try {
    check(existsSync(avi), 'the engine wrote no movie');
    const enc = spawnSync('ffmpeg', ['-v', 'error', '-y', '-ss', String(start / FPS), '-i', avi, '-t', String(seconds), '-c:v', 'libx264', '-crf', '20', '-pix_fmt', 'yuv420p', '-c:a', 'aac', '-b:a', '192k', '-movflags', '+faststart', mp4], { encoding: 'utf8' });
    check(enc.status === 0, `ffmpeg: ${enc.stderr}`);
    const probe = spawnSync('ffprobe', ['-v', 'error', '-show_entries', 'stream=codec_type,codec_name,width,height:format=duration', '-of', 'json', mp4], { encoding: 'utf8' });
    const p = JSON.parse(probe.stdout || '{}');
    const video = p.streams?.find((x) => x.codec_type === 'video'), audio = p.streams?.find((x) => x.codec_type === 'audio');
    info.length = Number(p.format?.duration ?? 0);
    info.video = video ? `${video.codec_name} ${video.width}x${video.height}` : null;
    check(!!video && info.length >= seconds - 1, `the clip is ${info.length} s`);
    check(!!audio, 'the mp4 has no audio stream');
    const vol = spawnSync('ffmpeg', ['-v', 'info', '-i', mp4, '-vn', '-af', 'volumedetect', '-f', 'null', '-'], { encoding: 'utf8' }).stderr ?? '';
    info.audio_mean_db = Number(vol.match(/mean_volume: (-?[\d.]+)/)?.[1] ?? -999);
    info.audio_max_db = Number(vol.match(/max_volume: (-?[\d.]+)/)?.[1] ?? -999);
    check(info.audio_max_db > -50, `the sound is silent (max ${info.audio_max_db} dB)`);
  } finally { rmSync(avi, { force: true }); }
  writeFileSync(join(out, `${name}.json`), JSON.stringify(info, null, 1));
}
writeFileSync(join(out, `${name}.log`), text);
console.log(JSON.stringify(info));
console.log(`film ${name}: ${passed} passed, ${failed} failed`);
process.exit(failed ? 1 : 0);
