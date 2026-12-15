// PERF1: frame times on every place the game has, in a real window, one game process for all of them.
//   node godot/tools/perf_floors.mjs <exe> [--port=4900] [--res=1280x720] [--tag=before] [--out=<dir>] [--stay=12]
//     [--only=first,prison,rec,1,3,4,5,6,7] [--shots] [--headless (no window: checks the script; times are CPU only)]
//     [--env=NAME=VALUE (repeatable: an environment variable for the game, for A/B runs)]
// Segments, in this order, each its own `perf start` .. `perf stop` (client/main.gd: every frame's real interval):
//   first   PLAY ALONE: the ride down to the run's first floor (the Clinic) and the arrival;
//   prison  the floor picker (HOST PLAYTEST) to the Prison: its dormitory hall;
//   rec     then the Recreation Room, in the same Prison (a teleport, no new floor);
//   1,3,4,5,6,7  the picker to floor N: 1 the Clinic, 3 the Annex, 4 the Playroom, 5 the Arboretum, 6 the Hanging
//           Ward, 7 the Reactor (floor 2 is the Clinic again).
// Each: from asking to the doors opening ("arrival": its worst frame is the arrival hitch, under the load card),
// then the same fixed path from where the run puts the player (a full turn in 4 s, 2.5 s walking ahead, a full turn
// back), then standing still to --stay seconds after the doors opened. Reported per segment: mean frame ms, the
// 99th percentile frame ms (the worst 1 %), the worst single frame, frames over 33 ms, draw calls and primitives
// (mean and highest), and the engine's monitors (nodes, objects, video memory) at the doors and at the end, so a
// floor that piles up nodes shows it. Vsync off, so a frame's time is what it costs. JSON to --out.
// <exe> may be the engine's console build (run from the repository root): the project in godot/ is run from source.
// Prints `perf_floors: N passed, M failed` (a segment fails only when it could not be measured).
// The game is started here and always stopped. Run it under the window rules (.local/briefs/WINDOW.md on the
// owner's PC: lock folder and mouse guard).
import { spawn } from 'node:child_process';
import { connect } from 'node:net';
import { mkdirSync, writeFileSync } from 'node:fs';

const exe = process.argv[2];
const arg = (k, d) => { const a = process.argv.find((x) => x.startsWith(`--${k}=`)); return a ? a.slice(k.length + 3) : d; };
const port = Number(arg('port', '4900'));
const res = arg('res', '1280x720');
const tag = arg('tag', 'run');
const out = arg('out', 'perf-out');
const stay = Number(arg('stay', '12'));
const only = arg('only', 'first,prison,rec,1,3,4,5,6,7').split(',');
const shots = process.argv.includes('--shots');
// SM1: --env=K=V (repeatable) starts the game with that environment variable, for A/B runs (e.g. SDL_JOYSTICK_HIDAPI=0).
const env = { ...process.env };
for (const a of process.argv.filter((x) => x.startsWith('--env='))) { const kv = a.slice(6); const i = kv.indexOf('='); if (i > 0) env[kv.slice(0, i)] = kv.slice(i + 1); }
mkdirSync(out, { recursive: true });
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
let passed = 0, failed = 0;
const t0 = Date.now();
const results = { tag, res, when: new Date().toISOString(), segments: {} };

const pct = (v, p) => { if (!v.length) return 0; const s = [...v].sort((a, b) => a - b); return s[Math.min(s.length - 1, Math.floor(p * s.length))]; };
const mean = (v) => (v.length ? v.reduce((a, b) => a + b, 0) / v.length : 0);
const r1 = (x) => Math.round(x * 10) / 10;
function frameStats(rows) {
  // row: [real ms, main's script ms of the frame before, draw calls, primitives, phase, every node's process ms and
  // physics ms of the frame before, (SM1) the link's poll ms, the HUD's _draw ms, every pixel-font draw's ms]
  const ms = rows.map((r) => r[0]);
  const worstAt = ms.indexOf(Math.max(...ms, 0));
  const secs = ms.reduce((a, b) => a + b, 0) / 1000;
  const p50 = pct(ms, 0.5);
  // SM1: hitches. Frames over twice the median (and over 8 ms) are spikes; the median gap between them names a
  // periodic cause (about 50 ms: the local host's 20 Hz tick; about 2750 ms: the engine's joypad scan).
  const spikesAt = []; let t = 0;
  for (const x of ms) { if (x > 2 * p50 && x > 8) spikesAt.push(t); t += x; }
  const gaps = spikesAt.slice(1).map((v, i) => v - spikesAt[i]);
  const col = (k) => rows.filter((r) => r.length > k).map((r) => r[k]);
  const split = (k) => { const v = col(k); return v.length ? { avg: r1(mean(v) * 100) / 100, p95: r1(pct(v, 0.95) * 100) / 100, max: r1(Math.max(...v) * 100) / 100 } : null; };
  return { frames: rows.length, secs: r1(secs), avgMs: r1(mean(ms) * 10) / 10, p50Ms: r1(p50), p95Ms: r1(pct(ms, 0.95)), p99Ms: r1(pct(ms, 0.99)),
    maxMs: r1(Math.max(0, ...ms)), over33: ms.filter((x) => x > 33.3).length, over20: ms.filter((x) => x > 20).length,
    over25: ms.filter((x) => x > 25).length, over50: ms.filter((x) => x > 50).length,
    hitchPerMin: secs > 0 ? r1(ms.filter((x) => x > 33.3).length * 60 / secs) : 0,
    spikes: spikesAt.length, spikeGapMs: gaps.length ? Math.round(pct(gaps, 0.5)) : null,
    worstScriptMs: rows[worstAt] ? r1(rows[worstAt][1]) : null,
    worstProcessMs: rows[worstAt + 1] && rows[worstAt + 1].length > 5 ? r1(rows[worstAt + 1][5] + rows[worstAt + 1][6]) : null,
    scriptMs: split(1), pollMs: split(7), hudDrawMs: split(8), fontMs: split(9),
    drawsAvg: Math.round(mean(rows.map((r) => r[2]))), drawsMax: Math.max(0, ...rows.map((r) => r[2])),
    primsAvg: Math.round(mean(rows.map((r) => r[3]))), primsMax: Math.max(0, ...rows.map((r) => r[3])) };
}

const game = spawn(exe, [...(process.argv.includes('--headless') ? ['--headless'] : []), ...(/godot.*console\.exe$/i.test(exe) ? ['--path', 'godot'] : []), '--disable-vsync', '--resolution', res, '--position', '40,40', '--', 'auto=1', `testport=${port}`, 'name=ANA', 'seed=perf1'],
  { stdio: ['ignore', 'pipe', 'pipe'], env });
const lines = [];
game.stdout.on('data', (b) => lines.push(String(b))); game.stderr.on('data', (b) => lines.push(String(b)));
try {
  let sock = null;
  for (let i = 0; i < 200 && !sock; i++) { sock = await new Promise((r) => { const s = connect(port, '127.0.0.1', () => r(s)); s.on('error', () => r(null)); }); if (!sock) await sleep(150); }
  if (!sock) throw new Error('no test channel');
  let buf = ''; const waiting = [];
  sock.on('data', (d) => { buf += d; let i; while ((i = buf.indexOf('\n')) >= 0) { const l = buf.slice(0, i); buf = buf.slice(i + 1); waiting.shift()?.(l); } });
  sock.on('error', () => {});
  const cmd = (c) => Promise.race([new Promise((r) => { waiting.push(r); sock.write(c + '\n'); }), sleep(30000).then(() => 'timeout')]);
  const json = async (c) => { try { return JSON.parse(await cmd(c)); } catch { return {}; } };
  const shot = async (name) => { if (shots) { await cmd('overlays 0'); await sleep(300); await cmd(`shot ${out}/${tag}-${name}.png`); await sleep(300); } };
  const path = async (until) => {
    await cmd('spin 90'); await sleep(4000); await cmd('spin 0');
    await cmd('move 1 0 0 0'); await sleep(2500); await cmd('stopmove');
    await cmd('spin -90'); await sleep(4000); await cmd('spin 0');
    await sleep(Math.max(0, until - Date.now()));
  };
  const measure = async (name, begin, arriving) => {
    const before = await json('where');
    await cmd('perf start');
    const tb = Date.now();
    await begin();
    let s = before;
    if (arriving) {
      for (let i = 0; i < 400; i++) {
        s = await json('where');
        const moved = s.place && s.built >= 0 && (s.place !== before.place || s.depth !== before.depth || name === 'first');
        if (moved && s.phase !== 'arriving' && s.phase !== 'riding' && s.phase != null) break;
        await sleep(100);
      }
    }
    const tOpen = Date.now();
    const mon0 = await json('perf mon');
    // The frames up to here are the arrival; mark the split by asking for the rows so far (stop, then start again).
    const arrival = arriving ? JSON.parse(await cmd('perf stop') || '[]') : [];
    await cmd('perf start');
    await cmd('click');
    await path(tOpen + stay * 1000);
    const rows = JSON.parse(await cmd('perf stop') || '[]');
    const mon1 = await json('perf mon');
    await shot(name);
    const seg = { place: s.place, depth: s.depth, phase: s.phase, askToOpenMs: tOpen - tb,
      arrival: arriving ? frameStats(arrival) : null, ride: null, walk: frameStats(rows), monOpen: mon0, monEnd: mon1 };
    if (arriving) {
      const ride = arrival.filter((r) => r[4] === 'riding');
      if (ride.length) seg.ride = frameStats(ride);
    }
    results.segments[name] = seg;
    writeFileSync(`${out}/rows-${tag}-${name}.json`, JSON.stringify({ arrival, rows }));
    const w = seg.walk, a = seg.arrival;
    console.log(`${name.padEnd(6)} ${String(s.place).padEnd(9)} avg ${w.avgMs} ms, p99 ${w.p99Ms}, worst ${w.maxMs} (main script ${w.worstScriptMs}, all process+physics ${w.worstProcessMs}), >33ms ${w.over33}` +
      (a ? `, arrival worst ${a.maxMs} (${tOpen - tb} ms to doors)` : '') + (seg.ride ? `, ride avg ${seg.ride.avgMs} p99 ${seg.ride.p99Ms} worst ${seg.ride.maxMs}` : '') +
      `, draws ${w.drawsAvg}/${w.drawsMax}, prims ${w.primsAvg}/${w.primsMax}, nodes ${mon0.nodes}->${mon1.nodes}, vmem ${Math.round((mon1.video_mem || 0) / 1048576)} MB`);
    const sp = (x) => (x ? `${x.avg}/${x.p95}/${x.max}` : '-');
    console.log(`  frames ${w.frames} in ${w.secs} s: p50 ${w.p50Ms} p95 ${w.p95Ms} p99 ${w.p99Ms} worst ${w.maxMs} ms; over 25 ms ${w.over25}, over 33 ms ${w.over33} (${w.hitchPerMin}/min), over 50 ms ${w.over50}; ` +
      `spikes ${w.spikes} (median gap ${w.spikeGapMs} ms); avg/p95/max ms: script ${sp(w.scriptMs)}, poll ${sp(w.pollMs)}, hud draw ${sp(w.hudDrawMs)}, font ${sp(w.fontMs)}`);
    const good = rows.length > 200 && !!s.place;
    if (good) passed++; else { failed++; console.log(`  FAIL ${name}: ${rows.length} frames, place ${s.place}`); }
  };
  await sleep(2500);
  if (only.includes('first')) {
    await measure('first', async () => {
      for (let i = 0; i < 200; i++) { if ((await cmd('ui alone')) === 'ok') break; await sleep(100); }
      for (let i = 0; i < 50; i++) { if ((await json('screen')).screen === 'face') break; await sleep(100); }
      await cmd('draw done');
    }, true);
  }
  const pick = (id) => async () => { await cmd('leave'); await sleep(800); await cmd('ui playtest'); await sleep(400); await cmd(`ui ${id}`); };
  for (const id of only.filter((x) => !['first', 'rec'].includes(x))) {
    const name = id === 'prison' ? 'prison' : `f${id}`;
    await measure(name, pick(id === 'prison' ? '0' : id), true);
    if (id === 'prison' && only.includes('rec')) {
      await measure('rec', async () => { await json('teleport 0 18 11'); await sleep(400); await json('standme 38.0 23.25'); await sleep(600); await cmd('face 30 20 1.6'); }, false);
    }
  }
} catch (e) { console.log('error', String(e)); failed++; }
finally {
  game.kill(); await sleep(1500);
  const all = lines.join('');
  const errs = all.split(/\r?\n/).filter((l) => /SCRIPT ERROR|null instance/i.test(l));
  console.log(`script errors in the game's log: ${errs.length}`); if (errs.length) console.log(errs.slice(-6).join('\n'));
  writeFileSync(`${out}/log-${tag}.txt`, all);
}
writeFileSync(`${out}/summary-${tag}.json`, JSON.stringify(results, null, 1));
console.log(`perf_floors ${tag}: ${passed} passed, ${failed} failed (${((Date.now() - t0) / 1000).toFixed(0)} s)`);
process.exit(failed ? 1 : 0);
