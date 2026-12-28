// The late floors over the real network (PL1): the Hanging Ward (floor 6) and the Reactor (floor 7) as normal
// levels, with two headless game clients against the real dedicated server (server/server.tscn) on 127.0.0.1,
// and the fallback switches. Every check compares what the two screens hold (each client's own snapshot, read
// through its test channel: `late`, `state`) and prints PASS or FAIL with the numbers it compared.
//   Main session (server on port P, late floors on, `depth=5 quota=0`): Ann and Bob ride down from the
//   Arboretum. The Ward: the same Ward (seed, houses) on both; Ann walks out, the lift waits while Bob is still
//   in it, leaves once both are clear; the same LIFT RETURNS clock; Ann works a winch and Bob's screen sees the
//   bridge move; Ann's reading near the Rigger is the same on both; both board when the lift returns (about ten
//   minutes: the Ward's own clock, not a setting) and ride on. The Reactor: the same plan and anchors, the power
//   holds and cuts on the same host time for both, the four stir, Ann fetches the fuse while Bob goes to meet the
//   four, a catch puts Bob down, Ann heals him with F held (the host's panel first drops the four back to a crawl,
//   so a two-player crew can survive the heal), power restored, the lift called, the tape carried out, both ride
//   up and arrive in the prison. A third client (Cy) joins after the cut and is compared with Ann;
//   he readies on Ready-up (the server admits only ready late joiners) and is admitted as the car reaches the prison.
//   Fallback A (server on P+6, `ward_place=0 reactor_place=0`): one client rides to floor 6 and must hand over to
//   the old Ward scene ("FLOOR ENTERED ward"; client/ward/review.tscn, inside the game).
//   Fallback B (server on P+8, `reactor_place=0`): one client walks the native Ward, boards, and rides to floor 7.
//   PL3: the old Reactor room is no longer in the game (IP1, the owner: "We don't want the extra packs. It should be
//   fully integrated into the game like everything else."; tests/test_floor_media.gd). A server started with
//   `reactor_place=0` still runs floor 7 by the old overlay's rules, and the game's own answer is the one checked:
//   the screen says the old room is not in this build ("FLOOR MEDIA MISSING reactor") and keeps the player in the
//   room on floor 7. Nothing here reads or mounts a floor pack.
// The two fallbacks run beside the main session (each is mostly waiting for the Ward's lift). Prints `N passed, M
// failed`; exit code 1 on any failure. Headless only: no window opens.
//
// PL2 (what this tool passes or fails on): only that the screens and the host AGREE (the same plan, the same clocks,
// the same events in the same order, the same holders and phases) and that nothing printed a script error. What the
// game does to the crew (catches, downs, a tape not carried out, a crew that did not ride up) is printed as FINDING
// with its numbers and is never a failure. Changes from PL1:
//   - the host sets the Ward's lift return (the live setting ward.lift_minutes, --lift-minutes=, default 1) on its
//     settings panel in the lobby, the way tools/play_settings.mjs does, so a full run takes minutes, not twenty;
//   - every client is polled about ten times a second for its own body against the host's row for it (main.gd
//     `split`) on every floor it walks (5, 6, 7 and the prison): a split above 0.5 m for more than 0.6 s fails;
//   - the Reactor is played as a crew would (see mainSession), with a medic that heals only once the four have
//     moved off;
//   - fallback A walks the old Ward room too (client/ward/review.gd's test walk, ward_handed_walk=1) and checks
//     that the old room hands the run back to the main game;
//   - --quick=1: the main session without the late joiner, and fallback A only (the hotfix chain's step).
//   node godot/tools/play_late.mjs [--port=4740] [--seed=late-1]
//        [--fallback=1] [--main=1] [--lift-minutes=1] [--quick=1] [--save-logs=DIR] [--break=clock|split]
// Ports: P server, P+1..P+3 the main session's test channels, P+6 / P+7 fallback A, P+8 / P+9 fallback B; all
// in 4740-5079. Stops every process it starts, also on failure.
// WC1: the server now plays the Ward with its lift called from a far house and the web (net/host_rules.gd ward_call,
// ward_web; `ward_call=0 ward_web=0` on the server's line turn them off). With the call on, the main session checks
// the Ward's lift as every floor's: it leaves once the crew is out, the same on both screens, no clock; the same
// station (house and button) and HUD line on both; Ann calls the car at the station (the prompt every floor has) and
// both see the same call; the press loads the Rigger's line at the station's house; the car arrives at the same host
// time on both; both stand on DOWN and ride to the Reactor (the same bell on both). If anyone is caught on the Ward,
// both screens must agree on the web (the hang point and times) and the other cuts them down with F held (the same cut
// on both, then "healed"); nobody caught is NOT COVERED, never a failure.
// PY1: the car boards for the game's 30 s. A hung crewmate is cut down before the call; the caller walks straight out of
// the station's house as the call is sent. After the main session, a short scenario on P+10..P+12 (--hung=0 leaves it
// out; --main=0 --fallback=0 --hung=1 runs it alone) has one player hung when the car leaves and checks that she is left behind (hungScenario).
// PLAY1 (FIX41): the crew acts on what the game says happened, never on a wall-clock guess. The press draws the Rigger to
// the station's house and his search can hold the caller there past the car's 30 s: the caller then calls again (a bell
// after the call that took nobody); the keeper holds the doors only when the caller is free and near enough with time
// left on the host's clock, and lets go when she is aboard or taken; a check after a hold allows exactly the seconds held
// (the host's holdChanged events, tools/late_hold.mjs); a walker still moving is not cut off by the clock (follow).
import { spawn } from 'node:child_process';
import { existsSync, mkdirSync, writeFileSync } from 'node:fs';
import { connect } from 'node:net';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { heldSeconds } from './late_hold.mjs';

const here = dirname(fileURLToPath(import.meta.url));
const project = resolve(here, '..');
const root = resolve(project, '..');
const arg = (k, d) => (process.argv.find((a) => a.startsWith(`--${k}=`)) ?? `--${k}=${d}`).split('=').slice(1).join('=');
const port = Number(arg('port', 4740));
const seed = arg('seed', 'late-1');
const doMain = arg('main', '1') === '1';
const doFallback = arg('fallback', '1') === '1';
/** --save-logs=DIR: every line the main session's server and clients printed, for reading after a failure. */
const saveLogs = arg('save-logs', '');
/** Test only: invert one comparison (the two clocks must differ) to prove the tool can fail. */
const breakClock = arg('break', '') === 'clock';
/** Test only: --break=split counts every split sample as one (the screen-versus-host check must then fail). */
const breakSplit = arg('break', '') === 'split';
/** PL2: the Ward's lift return (the live setting ward.lift_minutes), set by the host's panel before the run starts. */
const liftMinutes = Number(arg('lift-minutes', 1));
/** PL2: --quick=1: the main session and fallback A only (no Cy, no fallback B), for the hotfix chain. */
const quick = arg('quick', '0') === '1';
const godot = process.env.GODOT || join(root, 'tools', 'godot', 'Godot_v4.7.2-stable_win64_console.exe');
if (!existsSync(godot)) throw new Error(`no engine at ${godot}: set GODOT`);
/** PY1: --hung=0 leaves out the hung-crewmate scenario that runs after the main session. */
const doHung = arg('hung', doMain ? '1' : '0') === '1';
const P = { server: port, A: port + 1, B: port + 2, C: port + 3, fa: port + 6, fa1: port + 7, fb: port + 8, fb1: port + 9, hs: port + 10, hs1: port + 11, hs2: port + 12 };
<<<<<<< ours
for (const p of [...(doMain ? [P.server, P.A, P.B, P.C] : []), ...(doHung ? [P.hs, P.hs1, P.hs2] : []), ...(doFallback ? [P.fa, P.fa1, P.fb, P.fb1] : [])]) if (!((p >= 4740 && p <= 4879) || (p >= 4930 && p <= 4959))) throw new Error(`port ${p} is outside 4740-4879 and 4930-4959`);
=======
for (const p of [...(doMain ? [P.server, P.A, P.B, P.C] : []), ...(doHung ? [P.hs, P.hs1, P.hs2] : []), ...(doFallback ? [P.fa, P.fa1, P.fb, P.fb1] : [])]) if (!(p >= 4740 && p <= 5079)) throw new Error(`port ${p} is outside 4740-5079`);
>>>>>>> theirs
if (!(liftMinutes >= 1 && liftMinutes <= 20 && Number.isInteger(liftMinutes))) throw new Error(`--lift-minutes=${liftMinutes}: a whole number from 1 to 20 (the setting's range)`);
const SECRET = 'test-passphrase';

const procs = new Set();
const cleanup = () => { for (const p of procs) { try { p.kill(); } catch { /* gone */ } } };
process.on('exit', cleanup);
process.on('SIGINT', () => { cleanup(); process.exit(1); });
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const T0 = Date.now();
const log = (s) => console.log(`[${((Date.now() - T0) / 1000).toFixed(0).padStart(4)} s] ${s}`);

function launch(args, opts = {}) {
  const p = spawn(godot, args, { cwd: root, env: { ...process.env, ...(opts.env || {}) }, stdio: ['ignore', 'pipe', 'pipe'] });
  procs.add(p);
  const lines = [];
  const keep = (b) => { for (const l of String(b).split(/\r?\n/)) if (l.trim()) { lines.push(l); if (opts.echo && opts.echo.test(l)) log(`  [${opts.label}] ${l}`); } };
  p.stdout.on('data', keep);
  p.stderr.on('data', keep);
  let exited = false;
  p.on('exit', () => { exited = true; procs.delete(p); });
  return { p, lines, get exited() { return exited; } };
}

async function line(portN, label, isAlive) {
  let sock = null;
  for (let i = 0; i < 400 && !sock && isAlive(); i++) {
    sock = await new Promise((res) => { const s = connect(portN, '127.0.0.1', () => res(s)); s.on('error', () => res(null)); });
    if (!sock) await sleep(150);
  }
  if (!sock) throw new Error(`${label}: no line on ${portN}`);
  let buf = '';
  const waiting = [];
  sock.on('data', (d) => { buf += d; let i; while ((i = buf.indexOf('\n')) >= 0) { const l = buf.slice(0, i); buf = buf.slice(i + 1); waiting.shift()?.(l); } });
  // PL3: once the line is gone (an old Ward scene freed with its channel) a command answers {} at once: a write to a
  // closed socket never calls back, and the command would wait for ever.
  let gone = false;
  sock.on('error', () => { gone = true; while (waiting.length) waiting.shift()('{}'); });
  sock.on('close', () => { gone = true; while (waiting.length) waiting.shift()('{}'); });
  let chain = Promise.resolve();
  const cmd = (c) => { const run = chain.then(() => new Promise((res) => { if (gone || sock.destroyed) { res('{}'); return; } waiting.push(res); try { sock.write(c + '\n'); } catch { res('{}'); } })); chain = run.catch(() => {}); return run; };
  return { sock, cmd };
}

const SHOW = /FLOOR |WARD REVIEW (READY|STATE|RESULT|CONTACT)|SCRIPT ERROR|test channel/;
async function game(label, testport, args) {
  const g = launch(['--headless', '--path', project, '--', 'auto=1', `testport=${testport}`, ...args], { echo: SHOW, label });
  let conn = await line(testport, label, () => !g.exited).catch((e) => { throw new Error(`${e.message} (${g.lines.slice(-5).join(' | ')})`); });
  const c = {
    label, g,
    cmd: (x) => conn.cmd(x),
    state: async () => { try { return JSON.parse(await conn.cmd('state')); } catch { return {}; } },
    late: async () => { try { return JSON.parse(await conn.cmd('late')); } catch { return {}; } },
    /** After a scene hand back the channel is opened again by the new main scene. */
    reconnect: async () => { try { conn.sock.destroy(); } catch { /* */ } conn = await line(testport, label, () => !g.exited); },
    close: async () => { try { conn.sock.write('quit\n'); } catch { /* closed */ } await sleep(500); if (!g.exited) g.p.kill(); try { conn.sock.destroy(); } catch { /* */ } },
  };
  return c;
}

// PL3: `late_archive=memory`: the seed is fixed, and a tape carried out on one run is kept on disk for that seed
// (server/server.gd late_archive_root), so every later run would arrive to an empty table.
function server(p, label, extra) {
  return launch(['--headless', '--path', project, 'res://server/server.tscn', '--', 'server', `port=${p}`, 'bind=127.0.0.1', `seed=${seed}`, 'stats=30',
    'quota=0', 'watchers=0', 'orientation_campaign=0', 'depth=5', 'late_archive=memory', ...extra], { env: { GD_JOIN_SECRET: SECRET }, echo: /TEST:|not started|listening/, label });
}

const results = [];
const check = (name, ok, detail = '') => { results.push({ name, ok: !!ok, detail }); log(`${ok ? 'PASS' : 'FAIL'} ${name}${detail ? ` (${detail})` : ''}`); return !!ok; };
const skip = (name, why) => log(`NOT COVERED ${name} (${why})`);
async function until(fn, pred, ms = 30000, every = 80) {
  const end = Date.now() + ms;
  let v = await fn();
  while (!pred(v) && Date.now() < end) { await sleep(every); v = await fn(); }
  return v;
}
const scr = (s) => s.screen ?? {};
const inGame = (s) => s.phase !== undefined && s.phase !== null;
const J = (x) => JSON.stringify(x);
const r2 = (x) => (typeof x === 'number' ? x.toFixed(2) : String(x));
const flat = (a, b) => Math.hypot(a[0] - b[0], a[2] - b[2]);
const evOf = (l, ty) => (l.events ?? []).filter((e) => e.type === ty);
const clockSecs = (line) => { const m = /LIFT RETURNS IN (\d+):(\d\d)/.exec(line ?? ''); return m ? Number(m[1]) * 60 + Number(m[2]) : NaN; };

/** Both screens read until they report the same host tick (or the closest pair after `tries`). */
async function sameTick(x, y, tries = 60) {
  let best = null;
  for (let i = 0; i < tries; i++) {
    const [a, b] = await Promise.all([x.late(), y.late()]);
    const gap = Math.abs((a.tick ?? 0) - (b.tick ?? 0));
    if (!best || gap < best.gap) best = { a, b, gap };
    if (gap === 0) break;
    await sleep(7);
  }
  return best;
}

/** Joins a client through the start screen; resolves on the lobby. */
async function joinRoom(label, testport, url, name, extra = []) {
  const c = await game(label, testport, [`join=${url}`, `name=${name}`, `pass=${SECRET}`, ...extra]);
  await until(c.state, (s) => scr(s).screen === 'face', 40000);
  await c.cmd('draw done');
  await until(c.state, (s) => scr(s).screen === 'lobby' || inGame(s), 30000);
  return c;
}

/** Plan-floor steps: out of the car, call, board on the given side (play_day.mjs's moves). */
async function stepOut(cs) {
  for (const c of cs) {
    const p = JSON.parse(await c.cmd('plan')).car;
    await c.cmd(`face ${p.doorX - p.inX * 3} ${p.doorZ - p.inZ * 3}`);
    await c.cmd('move 1 0 0 0');
  }
  await sleep(1800);
  for (const c of cs) await c.cmd('stopmove');
}
async function callLift(c, ms = 30000) {
  const pl = JSON.parse(await c.cmd('plan'));
  await c.cmd(`walkto ${pl.landing.level} ${pl.landing.x} ${pl.landing.y} 3`);
  await until(c.state, (s) => s.auto !== 'walking', 30000);
  const car = pl.car;
  await c.cmd(`face ${car.doorX} ${car.doorZ} 2.0`);
  const s = await until(c.state, (x) => x.me?.canCall === true, ms, 150);
  await c.cmd('call');
  return until(c.state, (x) => ['coming', 'arriving', 'boarding'].includes(x.phase), 8000, 60).then((x) => ({ ok: ['coming', 'arriving', 'boarding'].includes(x.phase), canCall: s.me?.canCall, phase: x.phase }));
}
async function board(c, side = 'down') {
  const pl = JSON.parse(await c.cmd('plan'));
  const p = pl.car;
  await c.cmd(`walkto ${pl.landing.level} ${pl.landing.x} ${pl.landing.y} 3`);
  await until(c.state, (s) => s.auto !== 'walking', 30000);
  await c.cmd(`face ${p.doorX + p.inX * 2} ${p.doorZ + p.inZ * 2}`);
  await c.cmd('move 1 0 0 0');
  await until(c.state, (s) => s.me?.aboard === true && Math.abs((s.me.x - p.doorX) * p.inX + (s.me.z - p.doorZ) * p.inZ) > 1.1, 6000, 30);
  await c.cmd(side === 'bank' ? 'move 0 -1 0 0' : 'move 0 1 0 0');
  const s = await until(c.state, (x) => x.me?.side === side, 3000, 30);
  await c.cmd('stopmove');
  return s;
}

/** PL2: the host (the first client) sets ward.lift_minutes through its settings panel, as the host does on the night
 * (tools/play_settings.mjs's path: the panel's set, the room's desk, the tune notice); the others' panels must show it. */
async function setLift(host, others, tag) {
  if (liftMinutes === 10) { log(`  ${tag}: ward.lift_minutes left at the game's 10`); return; }
  const sent = await host.cmd(`panel set ward.lift_minutes ${liftMinutes}`);
  const ph = await until(async () => JSON.parse(await host.cmd('panel state')), (p) => p.asked?.['ward.lift_minutes'] === liftMinutes, 8000, 100);
  const po = others ? await until(async () => JSON.parse(await others.cmd('panel state')), (p) => p.asked?.['ward.lift_minutes'] === liftMinutes, 8000, 100) : ph;
  check(`${tag}: the host sets the Ward's lift to ${liftMinutes} min on the settings panel (the room's desk takes it; ${others ? 'the other panel shows it' : 'alone'})`,
    sent === 'sent' && ph.asked?.['ward.lift_minutes'] === liftMinutes && po.asked?.['ward.lift_minutes'] === liftMinutes,
    `"${sent}", asked on the host ${J(ph.asked)}, on the other ${J(po.asked)}`);
}

/** Into the run and down from the Arboretum (floor 5) to the Ward: out, call, board DOWN. */
async function rideToWard(cs, tag) {
  for (const c of cs) await c.cmd('ready');
  for (const c of cs) await until(c.state, inGame, 40000);
  for (const c of cs) await c.cmd('click');
  const a = await until(cs[0].state, (s) => s.phase === 'unloading' && s.client?.doors > 0.95, 40000);
  check(`${tag}: the run starts on the Arboretum (floor 5, server depth=5)`, a.depth === 5, `depth ${a.depth}, place ${a.place}`);
  await stepOut(cs);
  await until(cs[0].state, (s) => s.phase === 'away', 25000, 100);
  const called = await callLift(cs[0], 40000);
  check(`${tag}: the lift is called on floor 5 (quota=0)`, called.ok, J(called));
  await until(cs[0].state, (s) => s.phase === 'boarding', 120000, 200);
  for (const c of cs) await board(c, 'down');
  return until(cs[0].late, (l) => l.depth === 6 && l.ward, 90000, 150);
}

// ---- PL2: the screen against the host, every sample, on every floor a player walks (main.gd `split`).
// Each client is polled about ten times a second: its own body (what its screen walks) and the host's row for it
// in the newest snapshot. The host's row is a little behind the screen (the input's trip and one tick), so the
// split of a sample is the distance from the host's row to the screen's own path over the last 0.8 s (the trail),
// not to where the screen is now: a host that accepted the steps lies on that path; a host that refused them stays
// put while the path walks away. A split above SPLIT_LIMIT for longer than SPLIT_MOMENT is a failure.
const SPLIT_LIMIT = 0.5;
const SPLIT_MOMENT = 0.6;
const TRAIL_S = 0.8;
const splits = {};
const segDist = (p, a, b) => {
  const dx = b[0] - a[0]; const dz = b[2] - a[2];
  const L = dx * dx + dz * dz;
  const u = L > 1e-9 ? Math.max(0, Math.min(1, ((p[0] - a[0]) * dx + (p[2] - a[2]) * dz) / L)) : 0;
  const q = [a[0] + u * dx, a[1] + u * (b[1] - a[1]), a[2] + u * dz];
  return Math.hypot(p[0] - q[0], p[2] - q[2], (p[1] - q[1]) * 0.5);
};
function startSplit(c) {
  const st = { label: c.label, n: 0, byDepth: {}, trail: [], over: null, long: [], stop: false, done: null, key: '' };
  splits[c.label] = st;
  st.done = (async () => {
    while (!st.stop && !c.g.exited) {
      let s = {};
      try { s = JSON.parse(await c.cmd('split')); } catch { s = {}; }
      const now = Date.now();
      // Not while the car rides (nobody walks; the host has the crew in the car's own frame between floors).
      if (Array.isArray(s.screen) && Array.isArray(s.host) && s.status !== 'out' && s.phase !== 'riding') {
        const key = `${s.depth}/${s.place}/${s.screen[3]}`;
        if (key !== st.key) { st.trail = []; st.over = null; st.key = key; }
        st.trail.push({ t: now, p: s.screen });
        while (st.trail.length > 2 && now - st.trail[0].t > TRAIL_S * 1000) st.trail.shift();
        const raw = Math.hypot(s.host[0] - s.screen[0], s.host[2] - s.screen[2]);
        let d = raw;
        for (let k = 1; k < st.trail.length; k++) d = Math.min(d, segDist(s.host, st.trail[k - 1].p, st.trail[k].p));
        if (s.host[3] !== s.screen[3]) d = Math.max(d, 99);
        if (breakSplit) d = SPLIT_LIMIT + 1;
        st.n++;
        const bd = st.byDepth[s.depth] ??= { n: 0, max: 0, raw: 0, over: 0 };
        bd.n++; bd.max = Math.max(bd.max, d); bd.raw = Math.max(bd.raw, raw);
        if (d > SPLIT_LIMIT) {
          bd.over++;
          const sample = { tick: s.tick, hostNow: s.hostNow, depth: s.depth, place: s.place, phase: s.phase, status: s.status, d: +d.toFixed(2),
            host: s.host.slice(0, 3).map((x) => +Number(x).toFixed(2)), screen: s.screen.slice(0, 3).map((x) => +Number(x).toFixed(2)), seq: s.seq, ackIn: s.ackIn };
          if (!st.over) st.over = { from: now, first: sample, worst: sample, logged: false };
          if (d > st.over.worst.d) st.over.worst = sample;
          if (!st.over.logged && now - st.over.from > SPLIT_MOMENT * 1000) {
            st.over.logged = true;
            st.long.push(st.over);
            log(`  SPLIT ${c.label}: the host's row and the screen more than ${SPLIT_LIMIT} m apart for over ${SPLIT_MOMENT} s: first ${J(st.over.first)}, worst so far ${J(st.over.worst)}`);
          }
        } else if (st.over) {
          if (st.over.logged) st.over.secs = (now - st.over.from) / 1000;
          st.over = null;
        }
      }
      await sleep(90);
    }
  })();
  return st;
}
async function stopSplits() {
  for (const st of Object.values(splits)) st.stop = true;
  await Promise.allSettled(Object.values(splits).map((st) => st.done));
}
function splitChecks() {
  for (const st of Object.values(splits)) {
    const floors = Object.entries(st.byDepth).map(([d, b]) => `floor ${d}: ${b.n} samples, split at most ${b.max.toFixed(2)} m (screen to host now ${b.raw.toFixed(2)} m), ${b.over} over ${SPLIT_LIMIT} m`).join('; ');
    check(`split: ${st.label}'s screen and the host's row for ${st.label} never more than ${SPLIT_LIMIT} m apart for more than ${SPLIT_MOMENT} s`, st.n > 20 && st.long.length === 0,
      `${st.n} samples; ${floors}${st.long.length ? `; ${st.long.length} long splits, the first ${J(st.long[0].first)} worst ${J(st.long[0].worst)}` : ''}`);
  }
}
/** Long splits on a floor so far for one client (the Ward's winch check reads it). */
const longOn = (label, depth) => (splits[label]?.long ?? []).filter((o) => o.first.depth === depth);

// ---- Ward helpers: routes through the Ward walk model the screen walks with (main.gd `wardroute`).
// PL3: every waypoint of the route (0.3 m apart, each a step the walk model takes), at half a walk. A waypoint is
// passed once within 0.2 m or once the walker is nearer the next one than it is to it. PL2 aimed at every second
// waypoint at a full walk and dropped one once within 0.35 m: through the parlour's side door that cut the jamb and
// the walker stuck there (an offline replay of the route on the walk model, seed 183025961, did the same).
const PACE = 0.5;
// PLAY1: a route of 0.3 m steps at half a walk takes about 0.19 s a step (256 steps in 49 s in the build-40 chain). A
// walker still moving is never stopped by the clock before twice that (a 347-step way out of the station's house was cut
// at 60 s, 20 m short, and read as "stopped short"); a walker held still for 2.5 s (a shut door, his body) stops at once.
const STEP_MS = 400;
// PLAY3: near an open drop a route CREEPS (1.2 m/s). With the edges open (jumping and falling on by default) a route
// runs along open lips: a house's stair sides, its upper storey round the stairwell, the walkways. The walker is steered
// only once a poll, and under load a poll can take half a second or more, so at a corner a plain walk can carry it half
// a metre past the route and off the lip (build 44: Hal fell from house 2's upper storey, 3.9 m to its ground floor at
// 0.85, and was down; an offline replay of his route on the walk model, seed 183025961, steered every 0.33-0.75 s, fell
// in 44 of 60 walks, creeping in none). Creeping holds a walker at the lip, as a careful player stands. Everywhere else
// it walks as before (creeping the whole way made Ann too slow to reach the car while Bob held it). main.gd `wardroute`
// marks each waypoint within reach of a drop (its fourth number); the walker creeps from the one before such a waypoint
// to the fourth after it.
const EDGE_BEHIND = 1;
const EDGE_AHEAD = 4;
// PLAY3: walking (not creeping) is heard within rigger.steps_reach (9 m, flat) of the house he last went to (sim/ward/
// state.gd WD1), and after a call that is the station's house. A caller who missed the car walked back into it to call
// again and was caught, twice in one run (play3-late-4: Ann in the main session, Hal in the hung scenario). So a walker
// creeps within QUIET_REACH m of the station's house (its site's middle, as the game measures), to and from the button,
// as a careful crew does there. quietAt: per client, {x, z} of that middle (set once the Ward's houses are known).
const QUIET_REACH = 11;
const quietAt = new Map();
const quietFor = (c, l) => {
  const h = l?.wardModel?.layoutHouses?.[l?.ward?.extras?.stationHouse];
  if (h && Number.isFinite(h.x) && Number.isFinite(h.y)) quietAt.set(c, { x: h.x, z: h.y });
};
// PLAY3: how many waypoints each walker still has to go on the route it is following (the keeper reads Ann's).
const routeLeft = new Map();
async function follow(c, route, ms = 60000) {
  const end = Date.now() + Math.max(ms, route.length * STEP_MS);
  let i = 0;
  let last = null;
  let stuckSince = Date.now();
  let ended = 'out of time';
  while (i < route.length && Date.now() < end) {
    const s = await c.state();
    if (!s.me) { await sleep(60); continue; }
    const at = [s.me.x, s.me.y, s.me.z];
    while (i < route.length - 1 && (flat(at, route[i]) < 0.2 || flat(at, route[i + 1]) < flat(route[i], route[i + 1]))) i++;
    const w = route[i];
    if (i === route.length - 1 && flat(at, w) < 0.3) { ended = 'arrived'; break; }
    await c.cmd(`face ${w[0]} ${w[2]}`);
    routeLeft.set(c, route.length - i);
    const edge = route.slice(Math.max(0, i - EDGE_BEHIND), i + EDGE_AHEAD + 1).some((q) => q[3] === 1);
    const q = quietAt.get(c);
    const quiet = q != null && Math.hypot(at[0] - q.x, at[2] - q.z) < QUIET_REACH;
    await c.cmd(edge || quiet ? 'move 1 0 0 1' : `move ${PACE} 0 0 0`);
    if (last && flat(at, last) > 0.05) stuckSince = Date.now();
    if (Date.now() - stuckSince > 2500) { ended = `held still at step ${i} of ${route.length} (status ${s.me.status})`; break; }
    last = at;
    await sleep(45);
  }
  routeLeft.delete(c);
  await c.cmd('stopmove');
  await sleep(150);
  const s = await c.state();
  return { at: [s.me?.x, s.me?.y, s.me?.z], reached: route.length ? flat([s.me?.x, s.me?.y, s.me?.z], route[route.length - 1]) : NaN, ended };
}
/** Into the Ward's car from the parlour beside it, as a player does: face the spot inside and walk straight in
 * through the open doors (the route search for a spot inside the car can take 12 s and come back empty while the
 * boarding clock runs). Falls back to wardGo when the straight walk does not get aboard. */
async function intoCar(c, x, z, ms = 30000) {
  await c.cmd(`face ${x} ${z}`);
  await c.cmd('move 1 0 0 0');
  const s = await until(c.state, (q) => q.me?.aboard === true && Math.hypot(q.me.x - x, q.me.z - z) < 0.5, 5000, 30);
  await c.cmd('stopmove');
  if (s.me?.aboard === true) return { ok: true, at: [s.me.x, s.me.y, s.me.z], straight: true };
  // FIX41: say why the straight walk did not get aboard (what this screen and the host had at the door).
  const lw = await c.late();
  console.log(`DIAG straight walk not aboard: me ${J({ x: s.me?.x, z: s.me?.z, aboard: s.me?.aboard, status: s.me?.status, side: s.me?.side })} phase ${s.phase}, host body ${J(lw.hostBody)}, ward ${J(lw.ward).slice(0, 900)}`);
  return wardGo(c, x, z, ms);
}

/** PLAY2: `y`, when given, is the goal's feet height: the route ends on that storey (main.gd wardroute's fifth word). */
async function wardGo(c, x, z, ms = 60000, radius = 0.45, y = null) {
  const yArg = y == null ? '' : ` ${y}`;
  let res = null;
  for (let tries = 0; tries < 3; tries++) {
    const asked = Date.now();
    let route = JSON.parse(await c.cmd(`wardroute ${x} ${z} ${radius}${yArg}`));
    // Under load the route sometimes comes back empty and is there when asked again: one retry, said loudly.
    if (!route.length) {
      const lw = await c.late();
      console.log(`RETRY ward route to (${Number(x).toFixed(2)}, ${Number(z).toFixed(2)}) from ${J([lw.localBody?.x, lw.localBody?.y, lw.localBody?.z].map(r2))}: no route on the first ask (${Date.now() - asked} ms; encounter ${lw.ward?.encounter} house ${lw.ward?.house}, doors ${J(lw.ward?.doors)}, caught ${J(lw.ward?.caught)}, bridge ${lw.ward?.bridgeLowered}), asking once more in 1 s`);
      await sleep(1000);
      route = JSON.parse(await c.cmd(`wardroute ${x} ${z} ${radius}${yArg}`));
    }
    if (!route.length) return { ok: false, why: 'no route', reached: NaN };
    res = await follow(c, route, ms);
    if (Math.hypot(res.at[0] - x, res.at[2] - z) < radius + 0.4) return { ok: true, ...res, steps: route.length };
  }
  return { ok: false, why: `stopped short (${res?.ended})`, ...res };
}

/** PY1: the caller's way out, asked BEFORE the press (while he is idle somewhere else), then walked the moment the
 * call is sent: the route search from inside a house he is about to search can come back empty, and a second lost
 * asking again is a second inside his reach. Falls back to wardGo when no route was found beforehand. */
async function routeOut(c, x, z) {
  const r = JSON.parse(await c.cmd(`wardroute ${x} ${z} 0.45`));
  return r.length ? await noDetour(c, r) : null;
}
// FALL5: the route search is greedy (client/ward/route.gd GREED), and which way it takes out of the station's house
// depends on where in the button's 0.45 m circle the caller stands: from some spots (seed 183025961, house 2) it climbs
// the stair, wanders the upper storey for some 85 waypoints and comes back down, where from others it walks out of the
// ground floor's front door in about 40. Up there the search the press drew held Hal at the stair top until the car had
// gone, call after call, and on the fourth he was caught (b44-run3). A caller who means to leave goes out the way he
// came in: when the way out climbs off his storey and comes back to it, he asks for a way on his own storey to the
// first waypoint past that detour and takes it when it stays on the storey (it is no longer than the detour), then the
// rest of the route as it was. Nothing in the game changes: both are routes through the game's own walk model.
async function noDetour(c, r) {
  const y0 = r[0][1];
  const up = r.findIndex((q) => q[1] > y0 + 1.5);
  if (up < 0) return r;
  let back = -1;
  for (let i = r.length - 1; i > up; i--) if (r[i][1] > y0 + 1.5) { back = i; break; }
  const join = Math.min(r.length - 1, (back < 0 ? up : back) + 6);
  if (back < 0 || Math.abs(r[join][1] - y0) > 0.6) return r;
  const leg = JSON.parse(await c.cmd(`wardroute ${r[join][0]} ${r[join][2]} 0.3 ${r[join][1]}`));
  const stays = leg.length > 0 && leg.every((q) => Math.abs(q[1] - y0) < 1.5);
  log(`  way out: ${r.length} steps climbed a storey at step ${up} and came back at ${back}; on the storey instead: ${leg.length ? leg.length + ' steps' + (stays ? '' : ' (also climbs: kept the first)') : 'no route (kept the first)'}`);
  if (!stays || leg.length >= join) return r;
  return [...leg, ...r.slice(join + 1)];
}
function leaveBy(c, route, x, z, ms = 60000) {
  if (!route) return wardGo(c, x, z, ms);
  return follow(c, route, ms).then((res) => {
    const ok = Math.hypot(res.at[0] - x, res.at[2] - z) < 0.85;
    return ok ? { ok, ...res, steps: route.length } : { ok, why: `stopped short (${res.ended})`, ...res, steps: route.length };
  });
}

// ---- Reactor helpers: the station is a plan floor (2 m cells).
const cellOf = (x, z) => [Math.floor(x / 2), Math.floor(z / 2)];
async function approach(c, x, z, near, gait = '0', ms = 8000) {
  const end = Date.now() + ms;
  let s = await c.state();
  while (s.me && s.me.status === 'ok' && Math.hypot(s.me.x - x, s.me.z - z) > near && Date.now() < end) {
    await c.cmd(`face ${x} ${z}`);
    await c.cmd(gait === 'creep' ? 'move 1 0 0 1' : `move 1 0 ${gait} 0`);
    await sleep(50);
    s = await c.state();
  }
  await c.cmd('stopmove');
  return c.state();
}
async function goTo(c, x, z, near, gait = 'walk') {
  const [cx, cz] = cellOf(x, z);
  await c.cmd(`walkto 0 ${cx} ${cz} ${gait === 'sprint' ? 5 : 3} ${gait}`);
  await until(c.state, (s) => s.auto !== 'walking' || (s.me && Math.hypot(s.me.x - x, s.me.z - z) < near), 30000, 60);
  await c.cmd('stopwalk');
  return approach(c, x, z, near, gait === 'sprint' ? '1' : '0');
}
async function press(c, held = 400) { await c.cmd('use 1'); await sleep(held); await c.cmd('use 0'); }

// ---- PL2: the Reactor played sensibly. The four pursue the nearest standing player they can walk to, at 3.4 m/s
// (a sprint is 5, a walk 3), never into the cable crawl (creep only, 1.2 m/s).
const findings = [];
/** Something the game did to the crew (not a disagreement between the screens): reported, never a failure. */
const finding = (what, detail) => { findings.push({ what, detail }); log(`FINDING ${what} (${detail})`); };
const runners = (l) => (l.reactor?.crew ?? []).filter((b) => b[5] === 'zombie_run');
const nearRun = (l, x, z) => Math.min(Infinity, ...runners(l).map((b) => Math.hypot(b[0] - x, b[2] - z)));
const cellMid = (c) => [c[0] * 2 + 1, c[1] * 2 + 1];
/** While the medic has a client, the main flow leaves it alone. */
async function free(c) { while (c.medic) await sleep(100); }
/** To (x, z) through the plan (the client's own walkto), sprinting while a standing body is within `chased` m or
 * when asked, walking otherwise, or creeping. The last steps straight at it. Stops if this player goes down. */
async function drive(c, x, z, near, { creep = false, sprint = false, chased = 9, ms = 30000 } = {}) {
  await free(c);
  const end = Date.now() + ms;
  const [cx, cz] = cellOf(x, z);
  let gait = '';
  let s = await c.state();
  // PL3: a walk that has not shown as walking yet is not a walk that gave up: allow a few polls (and one more ask)
  // before the last stretch straight at the spot (a straight line from the lift to the tape's table meets walls).
  let idle = 0;
  while (s.me && s.me.status === 'ok' && Math.hypot(s.me.x - x, s.me.z - z) > Math.max(near, 1.6) && Date.now() < end && !c.medic) {
    const l = await c.late();
    const want = creep ? 'creep' : sprint || nearRun(l, s.me.x, s.me.z) < chased ? 'sprint' : 'walk';
    // walkto's 4th number is the pace in m/s, capped by the gait (play_link.gd walk_to): a sprint needs 5.
    if (want !== gait || (s.auto !== 'walking' && idle % 3 === 0)) { await c.cmd(`walkto 0 ${cx} ${cz} ${want === 'sprint' ? 5 : want === 'creep' ? 1.2 : 3} ${want}`); gait = want; }
    await sleep(110);
    s = await c.state();
    if (s.auto === 'walking') idle = 0;
    else if (gait === want && ++idle >= 6) {
      // walkto gave up (a cell it will not path to): the last stretch straight at the spot.
      break;
    }
  }
  await c.cmd('stopwalk');
  if (s.me?.status !== 'ok' || c.medic) return s;
  return approach(c, x, z, near, creep ? 'creep' : sprint ? '1' : '0', 6000);
}
/** Into the crawl by one of its mouths (outside cell, crawl cell) and on to a cell deeper in. */
async function intoCrawl(c, mouth, deep, opts = {}) {
  const o = cellMid(mouth.out);
  const i = cellMid(mouth.in);
  const d = cellMid(deep);
  let s = await drive(c, o[0], o[1], 0.6, opts);
  if (s.me?.status === 'ok') s = await approach(c, i[0], i[1], 0.45, 'creep', 8000);
  if (s.me?.status === 'ok') s = await approach(c, d[0], d[1], 0.5, 'creep', 8000);
  const inCrawl = s.me ? (s.me && cellKeyIn(s.me.x, s.me.z, mouth)) : false;
  return { s, inCrawl };
}
let crawlCells = new Set();
const cellKeyIn = (x, z) => crawlCells.has(cellOf(x, z).join(','));
/** Out of the crawl by a mouth: creep to its crawl cell, then out to the cell beyond. */
async function outOfCrawl(c, mouth) {
  await free(c);
  const i = cellMid(mouth.in);
  const o = cellMid(mouth.out);
  let s = await approach(c, i[0], i[1], 0.45, 'creep', 12000);
  if (s.me?.status === 'ok') s = await approach(c, o[0], o[1], 0.5, 'creep', 6000);
  return s;
}
/** To the landing at a sprint when chased, then in through the doors (board()). */
async function boardRun(c) {
  await free(c);
  const pl = JSON.parse(await c.cmd('plan'));
  const lx = pl.landing.x * 2 + 1;
  const lz = pl.landing.y * 2 + 1;
  const s = await drive(c, lx, lz, 1.0, { chased: 12 });
  if (s.me?.status !== 'ok') return { status: s.me?.status };
  const b = await board(c, 'down');
  return { status: b.me?.status, aboard: b.me?.aboard };
}
/** A background medic: when one player is down and the other on their feet, the other goes to heal them, but only
 * once no standing body is within SAFE m of the downed player (the catcher has moved off); holds F until they are up. */
function startMedic(cs) {
  const SAFE = 9;
  const m = { stop: false, log: [], done: null, hud: false };
  m.done = (async () => {
    while (!m.stop) {
      await sleep(200);
      const ss = await Promise.all(cs.map((c) => c.state()));
      const di = ss.findIndex((s) => s.me?.status === 'down');
      const hi = ss.findIndex((s) => s.me?.status === 'ok');
      if (di < 0) continue;
      const dn = cs[di];
      if (!m.hud) {
        m.hud = true;
        const t0 = Date.now();
        const dv = await until(dn.state, (s) => /^DOWN/.test(s.downs?.hud?.head ?? '') || s.me?.status !== 'down', 3000, 40);
        check('Reactor: the downed player has something to do within seconds (the timer and the line)', /^DOWN/.test(dv.downs?.hud?.head ?? '') && (dv.downs?.hud?.line ?? '') !== '',
          `${dn.label}: "${dv.downs?.hud?.head}" / "${dv.downs?.hud?.line}" / "${dv.downs?.hud?.line2}", ${r2((Date.now() - t0) / 1000)} s after the tool saw the down`);
      }
      if (hi < 0) continue;
      const hl = cs[hi];
      const l = await hl.late();
      const at = ss[di].me;
      const near = nearRun(l, at.x, at.z);
      if (near < SAFE) { continue; }
      hl.medic = true;
      try {
        await hl.cmd('stopwalk');
        m.log.push({ healer: hl.label, downed: dn.label, hostNow: l.hostNow, nearestStanding: +near.toFixed(1) });
        let s = await approach(hl, at.x, at.z, 0.9, '1', 8000);
        if (s.me?.status !== 'ok') continue;
        await hl.cmd(`face ${at.x} ${at.z} 0.2`);
        await hl.cmd('use 1');
        const up = await until(async () => ({ d: await dn.state(), l: await hl.late(), h: await hl.state() }),
          (x) => x.d.me?.status !== 'down' || x.h.me?.status !== 'ok' || nearRun(x.l, at.x, at.z) < 2.5, 6000, 60);
        await hl.cmd('use 0');
        m.log.push({ healed: up.d.me?.status === 'ok', downed: up.d.me?.status, healer: up.h.me?.status, hostNow: up.l.hostNow });
      } finally { hl.medic = false; }
    }
  })();
  return m;
}

/** WC1: the web through the real room. If one of the two is hung in the web, both screens must hold the same web row
 * (hang point, catch and hang times); the other walks under the cocoon and holds F until the host cuts them down, and
 * both screens must see the same cut and the player healed. Nobody caught: NOT COVERED (the Rigger decides). */
async function webRescue(A, B) {
  let [la, lb] = [await A.late(), await B.late()];
  const web = la.ward?.extras?.web ?? {};
  const ids = Object.keys(web);
  if (!ids.length) { skip('Ward (web): a crewmate hung and cut down', 'nobody was caught on this run'); return; }
  const id = ids[0];
  const rescuer = la.me === id ? B : A;
  const other = rescuer === A ? B : A;
  const ra = web[id];
  const rb = (lb.ward?.extras?.web ?? {})[id];
  check('Ward (web): both screens hold the same web: the hang point and the catch and hang times', rb && J(ra) === J(rb), `A ${J(ra)} B ${J(rb)}`);
  const pts = la.ward.extras.hangPoints ?? [];
  const hp = pts[ra.point];
  if (!hp || ids.length > 1) { finding('both caught, or no hang point', J(web)); return; }
  await until(rescuer.late, (x) => (x.hostNow ?? 0) >= ra.hangAt, 10000, 100);
  const go = await wardGo(rescuer, hp[0], hp[2], 90000, 0.8);
  log(`  ${rescuer.label} under the cocoon of ${id} at ${J(hp)}: ${J({ ok: go.ok, why: go.why })}`);
  await rescuer.cmd('use 1');
  const cut = await until(rescuer.late, (x) => evOf(x, 'ward_cut').some((e) => e.id === id) || !x.ward, 12000, 100);
  await rescuer.cmd('use 0');
  [la, lb] = [await until(A.late, (x) => evOf(x, 'ward_cut').length > 0, 3000, 50), await until(B.late, (x) => evOf(x, 'ward_cut').length > 0, 3000, 50)];
  const ca = evOf(la, 'ward_cut')[0];
  const cb = evOf(lb, 'ward_cut')[0];
  const healed = evOf(await other.late(), 'healed').find((e) => e.playerId === id && e.cut === true);
  check('Ward (web): cut down with F held: the same cut on both screens, and they stand (healed)', ca && cb && J(ca) === J(cb) && healed && !(cut.ward?.caught ?? []).includes(id),
    `A ${J(ca)} B ${J(cb)}, healed ${J(healed)}`);
}

// ======================================================================================================
async function mainSession() {
  const url = `ws://127.0.0.1:${P.server}`;
  const srv = server(P.server, 'server', []);
  await until(async () => srv.lines.join('\n'), (t) => t.includes('listening on') || srv.exited, 40000);
  if (!check('main: the server starts with the late floors on', srv.lines.join('\n').includes('listening on'), srv.lines.slice(-3).join(' | '))) return;
  let A = null; let B = null; let C = null;
  try {
    A = await joinRoom('A', P.A, url, 'Ann');
    B = await joinRoom('B', P.B, url, 'Bob');
    await until(A.state, (s) => (scr(s).people ?? []).length >= 2, 20000);
    await setLift(A, B, 'main');
    // PY1: the car boards for the game's 30 s (no lift.board allowance). The crew cuts a hung crewmate down BEFORE Ann
    // calls the car, and the rescuer walks back while the car comes; a crewmate still hung when it leaves is left behind
    // (the owner, 21 Nov: "Act as if they didn't make it to the elevator car which is what happened"), and that is checked.
    startSplit(A);
    startSplit(B);
    let l = await rideToWard([A, B], 'main');
    // ---------------- The Ward.
    let [la, lb] = [await until(A.late, (x) => x.wardModel, 20000), await until(B.late, (x) => x.wardModel, 20000)];
    check('Ward: both screens hold a native Ward block on floor 6 and draw it in the main scene', la.depth === 6 && lb.depth === 6 && la.ward?.native === true && lb.ward?.native === true && la.wardDrawn && lb.wardDrawn,
      `A depth ${la.depth} native ${la.ward?.native} drawn ${la.wardDrawn} media ${la.wardModel?.media}; B depth ${lb.depth} native ${lb.ward?.native} drawn ${lb.wardDrawn} media ${lb.wardModel?.media}`);
    check('Ward: the same seed and the same houses on both', la.ward.seed === lb.ward.seed && la.wardModel.seed === la.ward.seed && J(la.wardModel.layoutHouses) === J(lb.wardModel.layoutHouses) && J(la.wardModel.switches) === J(lb.wardModel.switches),
      `seed A ${la.ward.seed} B ${lb.ward.seed}, run seed ${la.seed}; ${la.wardModel.houses} houses, ${la.wardModel.switches.length} winch switches`);
    const door = la.wardModel.liftDoor;
    // WC1: the lift called from the station (the server's default), or the old clock.
    const wardCalled = la.ward?.extras?.called === true;
    // Every floor's lift events are in the screens' lists from floor 5 on: the Ward's are those from its arrival.
    const wardT0 = (evOf(la, 'rodeDown').find((e) => e.depth === 6) ?? { t: 0 }).t;
    const evW = (x, ty) => evOf(x, ty).filter((e) => e.t >= wardT0);
    if (wardCalled) for (const [c, l] of [[A, la], [B, lb]]) quietFor(c, l);
    log(`  the Ward's lift is ${wardCalled ? 'called from the station in house ' + la.ward.extras.stationHouse + ' at ' + J(la.ward.extras.station) : 'on its clock'}`);
    check('Ward: the lift waits with the crew in it (unloading on both)', la.ward.phase === 'unloading' && lb.ward.phase === 'unloading', `A ${la.ward.phase}, B ${lb.ward.phase}`);
    // Ann out first; Bob stays in the car.
    const outA = await wardGo(A, door[0] - 0.3, door[2] + 2.6, 20000);
    await sleep(2500);
    [la, lb] = [await A.late(), await B.late()];
    check('Ward: Ann out, Bob still in the car: the lift has not left (both screens)', outA.ok && la.ward.phase === 'unloading' && lb.ward.phase === 'unloading',
      `Ann ${r2(outA.reached)} m from her spot, ${r2(outA.at?.[2] - door[2])} m past the doors; phases A ${la.ward.phase} B ${lb.ward.phase}`);
    const outB = await wardGo(B, door[0] + 0.5, door[2] + 2.6, 20000);
    [la, lb] = [await until(A.late, (x) => x.ward?.phase === 'away', 5000, 50), await until(B.late, (x) => x.ward?.phase === 'away', 5000, 50)];
    check('Ward: both clear: the lift leaves (away on both)', outB.ok && la.ward.phase === 'away' && lb.ward.phase === 'away', `Bob ${r2(outB.at?.[2] - door[2])} m past the doors; A ${la.ward.phase} B ${lb.ward.phase}`);
    if (wardCalled) {
      const gone = [evW(la, 'carLeft').find((e) => e.reason === 'unloaded'), evW(lb, 'carLeft').find((e) => e.reason === 'unloaded')];
      check('Ward (called): the lift leaves the crew as on every floor, the same host event on both, and no clock',
        gone[0] && gone[1] && gone[0].t === gone[1].t && !evOf(la, 'ward_departed').length && la.ward.collectionAt < 0,
        `A ${J(gone[0])} B ${J(gone[1])}, collectionAt ${la.ward.collectionAt}`);
      await sleep(1200);
      const pair = await sameTick(A, B);
      const ea = pair.a.ward.extras ?? {};
      const eb = pair.b.ward.extras ?? {};
      const same = J(ea.station) === J(eb.station) && ea.stationHouse === eb.stationHouse && pair.a.clockLine === pair.b.clockLine;
      check('Ward (called): both see the same station (house and button) and the same HUD line, with no clock on it',
        breakClock ? !same : same && ea.stationHouse > 0 && /CALL/.test(pair.a.clockLine ?? '') && !/RETURNS/.test(pair.a.clockLine ?? ''),
        `station A ${J(ea.station)} (house ${ea.stationHouse}) B ${J(eb.station)} (house ${eb.stationHouse}); lines "${pair.a.clockLine}" / "${pair.b.clockLine}"`);
    } else {
      const dep = [evOf(la, 'ward_departed')[0], evOf(lb, 'ward_departed')[0]];
      check('Ward: the departure is the same host event on both', dep[0] && dep[1] && dep[0].t === dep[1].t, `A t ${dep[0]?.t}, B t ${dep[1]?.t}`);
      check(`Ward: the lift is due back ${liftMinutes} min after it left (ward.lift_minutes), the same collectionAt on both`,
        dep[0] && Math.abs(la.ward.collectionAt - dep[0].t - liftMinutes * 60) < 1e-6 && la.ward.collectionAt === lb.ward.collectionAt,
        `departed ${dep[0]?.t}, collectionAt A ${la.ward.collectionAt} B ${lb.ward.collectionAt}: ${r2(la.ward.collectionAt - (dep[0]?.t ?? 0))} s`);
      await sleep(1200);
      const pair = await sameTick(A, B);
      const ca = clockSecs(pair.a.clockLine);
      const cb = clockSecs(pair.b.clockLine);
      const left = pair.a.ward.collectionAt - pair.a.hostNow;
      const sameClock = pair.a.ward.collectionAt === pair.b.ward.collectionAt && Math.abs(ca - cb) <= 1;
      check('Ward: both see the same LIFT RETURNS clock (same collectionAt, lines within a second, read on ticks within one)', breakClock ? !sameClock : sameClock && Math.abs(ca - left) <= 1.5 && pair.gap <= 1,
        `A "${pair.a.clockLine}" B "${pair.b.clockLine}", collectionAt A ${pair.a.ward.collectionAt} B ${pair.b.ward.collectionAt}, host left ${r2(left)} s, ticks ${pair.a.tick}/${pair.b.tick}`);
    }
    if (breakClock || breakSplit) throw new Error('--break: the session stops after the Ward clock check');
    // The winch: Ann goes to a switch on a house other than the parlour (Bob waits in the parlour).
    const sw = la.wardModel.switches.map((s, k) => ({ ...s, k, d: Math.hypot(s.position[0] - door[0], s.position[2] - door[2]) })).sort((x, y) => (x.house === 0) - (y.house === 0) || x.d - y.d);
    let at = null; let used = null;
    for (const s of sw) {
      at = await wardGo(A, s.position[0], s.position[2], 90000, 0.9);
      log(`  Ann to winch switch ${s.k} (house ${s.house}) at ${J(s.position.map(r2))}: ${J({ ok: at.ok, why: at.why, steps: at.steps, at: at.at?.map(r2) })}`);
      if (at.ok) { used = s; break; }
    }
    lb = await B.late();
    const before = lb.ward?.bridgeLowered;
    let reach = NaN;
    if (used) {
      // The last steps straight at the switch (the host's reach is 1.25 m, height included), CREEPING, and only to
      // 0.6 m. PLAY2: the switch hangs over the drop beside the walkway; on Ann's line the deck ends about 0.23 m short
      // of it (seed 183025961, switch 0 of house 5). With the edges open a plain walk to 0.35 m overshot by a poll and
      // stepped off into the web (build 44, twice); creeping holds a walker at the lip, as a careful player stands.
      const sp = used.position;
      let s = await A.state();
      for (let k = 0; k < 40 && Math.hypot(s.me.x - sp[0], s.me.z - sp[2]) > 0.6; k++) {
        await A.cmd(`face ${sp[0]} ${sp[2]}`);
        await A.cmd('move 0.5 0 0 1');
        await sleep(40);
        s = await A.state();
      }
      await A.cmd('stopmove');
      await sleep(300);
      s = await A.state();
      reach = Math.hypot(s.me.x - sp[0], s.me.y - sp[1], s.me.z - sp[2]);
      for (let k = 0; k < 3 && (await B.late()).ward?.bridgeLowered === before; k++) {
        await press(A, 500);
        lb = await until(B.late, (x) => x.ward?.bridgeLowered !== before, 2000, 40);
      }
      const lw = await A.late();
      const hb = lw.hostBody ?? {};
      const hostReach = Math.hypot(hb.x - sp[0], hb.y - sp[1], hb.z - sp[2]);
      log(`  Ann at ${J([s.me.x, s.me.y, s.me.z].map(r2))} (her own screen ${J(lw.localBody)}, the host's row ${J(hb)}: ${r2(hostReach)} m), the switch at ${J(sp.map(r2))}: ${r2(reach)} m (reach 1.25); prompt "${lw.prompt}"; use events ${J(evOf(lw, 'ward_bridge'))}`);
      reach = hostReach;
    }
    la = await A.late();
    const wardLong = longOn('A', 6);
    check('Ward: on the walk to the winch the host accepts Ann\'s steps (her screen and the host\'s row for her stay within 0.5 m)', !wardLong.length && Number.isFinite(reach) && reach <= 1.25,
      wardLong.length ? `split from ${J(wardLong[0].first)}, worst ${J(wardLong[0].worst)}, lift door ${J(door)}; at the switch the host has her ${r2(reach)} m from it` : `host row ${r2(reach)} m from the switch`);
    const bev = [evOf(la, 'ward_bridge').at(-1), evOf(lb, 'ward_bridge').at(-1)];
    check('Ward: Ann works the winch and Bob\'s screen sees the bridge move (block and drawn walk model)', used && lb.ward.bridgeLowered !== before && lb.wardModel.bridgeLowered === lb.ward.bridgeLowered && la.ward.bridgeLowered === lb.ward.bridgeLowered,
      `switch ${used?.k} house ${used?.house}; Bob's bridge ${before} -> ${lb.ward.bridgeLowered} (walk model ${lb.wardModel?.bridgeLowered}), Ann's ${la.ward.bridgeLowered}`);
    check('Ward: the bridge event is the same host time on both', bev[0] && bev[1] && bev[0].t === bev[1].t && bev[0].lowered === bev[1].lowered, `A ${J(bev[0])} B ${J(bev[1])}`);
    // The winch is heard: the Rigger of that house comes. Ann raises the instrument near it.
    la = await until(A.late, (x) => ['searching', 'climbing', 'warning'].includes(x.ward.encounter), 4000, 50);
    const enc = la.ward.encounter;
    await A.cmd('raise 1');
    await until(A.late, (x) => x.ward.encounter === 'searching' || x.ward.encounter === 'idle', 6000, 60);
    await sleep(4000);
    await A.cmd('raise 0');
    // The reading closes when the instrument comes down; wait for its event on both screens.
    await until(A.late, (x) => evOf(x, 'readingClosed').length > 0, 3000, 100);
    await until(B.late, (x) => evOf(x, 'readingClosed').length > 0, 3000, 100);
    [la, lb] = [await A.late(), await B.late()];
    const rA = evOf(la, 'readingClosed');
    const rB = evOf(lb, 'readingClosed');
    const [sa, sb] = [await A.state(), await B.state()];
    // `tapes` in a client's state is that player's own pocket: Ann's holds her reading, Bob's nothing of hers.
    const annSum = rA.filter((e) => e.playerId === la.me).reduce((a, e) => a + e.value, 0);
    if (!rA.length) finding('no reading closed near the Rigger on the Ward', `encounter ${enc} (house ${la.ward.house}), caught ${J(la.ward.caught)}`);
    check('Ward: the readings near the Rigger, the same on both screens (and in Ann\'s own pocket)', J(rA) === J(rB) && Math.abs((sa.tapes?.value ?? 0) - annSum) < 0.01,
      `encounter ${enc} (house ${la.ward.house}); Ann's readings on A ${J(rA.map((e) => [e.playerId, e.value, e.t]))}, on B ${J(rB.map((e) => [e.playerId, e.value, e.t]))}; tapes A ${J(sa.tapes)} B ${J(sb.tapes)}`);
    const caught = [la.ward.caught, lb.ward.caught];
    if (caught[0].length) log(`  caught on the Ward: ${J(caught[0])}`);
    // PY1: anyone hung so far is cut down first (webRescue), then Ann calls the car at the station while the rescuer
    // walks back to the parlour beside the lift.
    let rescuerBack = null;
    let keeper = null;
    if (wardCalled) {
      await webRescue(A, B);
      const lw = await B.late();
      if (lw.ward && !(lw.ward.caught ?? []).includes(lw.me) && Math.hypot((lw.localBody?.x ?? 0) - door[0], (lw.localBody?.z ?? 0) - door[2]) > 8) {
        rescuerBack = wardGo(B, door[0] + 0.3, door[2] + 2.2, 60000);
      }
    }
    // WC1: Ann calls the car at the station, then everyone goes back to the lift.
    let calledAt = null;
    // PY1: the press loads the Rigger's line at the station's house (rigger.call_heard); he warns, climbs and then
    // searches that house with its doors held. A sensible caller presses and walks straight out of the house: the walk
    // back starts the moment the call is sent, and the checks below read the screens while she goes.
    let leaving = null;
    // PLAY1: the keeper decides on the game's own clock (the car's arrival and the host's time) whether a hold can bring
    // Ann in: while she is held in the station's house far off, Bob stays on the landing and the car goes empty (she
    // calls again, below); once she is free and can make it (PLAY3, below) with more than HOLD_MARGIN s of the car's wait left,
    // he steps in and holds the doors for her, and lets go when she is aboard or taken. keeperHolding: his hold is on.
    // PLAY3: the keeper holds only when Ann can make it on the game's own clock: the doors can be held lift.hold (15 s,
    // the default this run keeps) on top of what is left of the car's wait (the bell waits while they are held, sim/run.gd
    // boarding), and Ann needs the route she still has to walk (0.3 m a waypoint) at a creep (1.2 m/s, the slowest she
    // goes) plus WALK_IN s from the parlour into the car. Measured in a straight line (15 m) the hold ran out about 1 s
    // before she was in (play3-late-3: 15 m straight was 20 m and more of route). When she cannot make it the car goes
    // empty and she calls again, as below.
    const HOLD_S = 15;
    const WALK_IN = 5;
    const annNeeds = () => { const n = routeLeft.get(A); return n == null ? Infinity : n * 0.3 / 1.2 + WALK_IN; };
    const HOLD_MARGIN = 5;
    let keeperHolding = false;
    const annFrom = (lw) => Math.hypot((lw.localBody?.x ?? 0) - door[0], (lw.localBody?.z ?? 0) - door[2]);
    const arrivalAfter = (x, t) => evW(x, 'carArrived').filter((e) => e.t >= (t ?? 0)).at(0);
    const keeperFor = () => (async () => {
      const lb0 = await until(B.late, (x) => x.ward?.phase === 'boarding' || !x.ward || x.depth === 7, 150000, 200);
      if (lb0.ward?.phase !== 'boarding') return 'no boarding';
      const arrT = arrivalAfter(lb0, calledAt)?.t ?? lb0.hostNow ?? 0;
      for (;;) {
        const [la0, lb1] = [await A.late(), await B.late()];
        if (lb1.ward?.phase !== 'boarding') return `the car went (phase ${lb1.ward?.phase}) with Ann ${r2(annFrom(la0))} m off`;
        if ((lb1.ward?.caught ?? []).length) return 'someone hangs: the car does not wait (PY1)';
        const d = annFrom(la0);
        if (d < 4) return 'Ann near';
        const left = arrT + 30 - (lb1.hostNow ?? 0);
        if (left > HOLD_MARGIN && annNeeds() <= left + HOLD_S - 2) break;
        if (left <= HOLD_MARGIN) {
          await until(B.late, (x) => x.ward?.phase !== 'boarding', 15000, 200);
          return `Ann ${r2(d)} m off with ${r2(left)} s of the wait left: Bob stays on the landing and the car goes empty`;
        }
        await sleep(200);
      }
      await intoCar(B, door[0] + 0.3, door[2] - 2.1, 20000);
      await B.cmd('hold 1');
      keeperHolding = true;
      // FIX41: and lets go the moment she is taken (hung, the car does not wait for her: PY1), as a player would.
      const a1 = await until(A.state, (x) => x.me?.aboard === true || x.me?.status === 'caught', 25000, 100);
      await B.cmd('hold -');
      keeperHolding = false;
      return `held for Ann (aboard ${a1.me?.aboard === true}, status ${a1.me?.status})`;
    })();
    // PLAY1: Ann's call from the station, as a careful player makes it: not into the station's house while his hand is
    // out (she waits, on the game's own encounter, until he is idle), then on the button, the press, straight out.
    let callNo = 0;
    const annCalls = async () => {
      callNo++;
      la = await A.late();
      // Still hung after the rescue (it failed), Ann watches a crewmate and her screen has no Ward block: the rest needs her.
      if (!la.ward || ((await B.late()).ward?.caught ?? []).includes(la.me)) throw Object.assign(new Error(), { stop: true, message: `Ann is still hung in the web (the rescue did not cut her down), so she cannot call the car` });
      const st = la.ward.extras.station;
      const calm = await until(A.late, (x) => x.ward?.encounter === 'idle' || !x.ward, 60000, 250);
      log(`  Ann to the station (call ${callNo}): his encounter ${calm.ward?.encounter} (house ${calm.ward?.house})${calm.ward?.encounter === 'idle' ? '' : ' after 60 s of waiting: she goes anyway'}`);
      // PY1: on the button's own spot (a walker's spot, sim/ward/state.gd), not 1.2 m short of it: from some of those
      // spots the route out came back empty and the escape lost a second asking again.
      // PLAY2: on the button's storey: from the winch the flat route ended right over the button, a storey up (y 3.90
      // against 0.85, seed 183025961), where no call is in reach.
      let go = await wardGo(A, st[0], st[2], 90000, 0.45, st[1]);
      for (let k = 0; k < 4 && !go.ok; k++) {
        await until(A.late, (x) => x.ward?.encounter === 'idle' || !x.ward, 20000, 250);
        go = await wardGo(A, st[0], st[2], 90000, 0.45, st[1]);
      }
      let s1 = await until(A.state, (x) => x.me?.canCall === true, 6000, 100);
      if (s1.me?.canCall !== true) {
        // The walk can end beside the button but not at it (another room of the home, or a storey off): say where she
        // is, then step to the button's own spot as a player would, and look again.
        const lw0 = await A.late();
        log(`  Ann cannot call yet: phase ${s1.phase}, Ward lift ${lw0.ward?.phase}, at ${J([s1.me?.x, s1.me?.y, s1.me?.z].map(r2))}, button ${J(st.map(r2))}`);
        await wardGo(A, st[0], st[2], 30000, 0.25, st[1]);
        s1 = await until(A.state, (x) => x.me?.canCall === true, 6000, 100);
        log(`  after a step to the button: canCall ${s1.me?.canCall}, phase ${s1.phase}, at ${J([s1.me?.x, s1.me?.y, s1.me?.z].map(r2))}`);
      }
      const lp = await A.late();
      const outA = await routeOut(A, door[0] - 0.3, door[2] + 2.2);
      log(`  Ann at the station (house ${la.ward.extras.stationHouse}): ${J({ ok: go.ok, why: go.why })}, canCall ${s1.me?.canCall}, prompt "${lp.prompt}", her way out ${outA ? outA.length + ' steps' : 'not found yet'}`);
      const before = calledAt;
      await A.cmd('call');
      leaving = leaveBy(A, outA, door[0] - 0.3, door[2] + 2.2);
      // The crew holds the doors for a straggler: if the car comes while Ann is still on her way back (his search can
      // hold her in the station's house), Bob, by the lift, steps in and holds the doors until she is aboard (the hold
      // has its own limit). DOOR1: and with everyone aboard he lets go, and the doors close soon after. PLAY1: keeperFor.
      const newCall = (x) => evW(x, 'called').filter((e) => before == null || e.t > before).at(0);
      [la, lb] = [await until(A.late, (x) => newCall(x) != null, 5000, 50), await until(B.late, (x) => newCall(x) != null, 5000, 50)];
      const cA = newCall(la);
      const cB = newCall(lb);
      check(callNo === 1 ? 'Ward (called): Ann calls the car at the station (the prompt every floor has), the same call on both screens'
        : `Ward (called): Ann calls the car again (call ${callNo}) after it went without her, the same call on both screens`,
        s1.me?.canCall === true && cA && cB && cA.t === cB.t && cA.floorsAway === cB.floorsAway,
        `canCall ${s1.me?.canCall}, prompt "${lp.prompt}"; A ${J(cA)} B ${J(cB)}`);
      calledAt = cA?.t ?? null;
      keeper = keeperFor();
      const heard = await until(A.late, (x) => evOf(x, 'ward_line_loaded').some((e) => e.t >= (calledAt ?? 0) - 1e-6), 3000, 50);
      const line0 = evOf(heard, 'ward_line_loaded').filter((e) => e.t >= (calledAt ?? 0) - 1e-6)[0];
      if (line0 && line0.house === la.ward.extras.stationHouse) check('Ward (called): the press is heard: the Rigger\'s line loads at the station\'s house', true, J(line0));
      else finding('the call at the station did not load his line at its house (he may have been busy with another noise)', `line ${J(line0)}, encounter ${heard.ward?.encounter} house ${heard.ward?.house}`);
    };
    // Back to the parlour beside the lift to wait.
    // Back to the lift. A house whose Rigger is searching holds its door as the arm does (sim/ward/state.gd
    // walk_clear): when there is no way out, wait for the encounter to end and try again.
    const annBack = async () => {
      let backA = leaving ? await leaving : await wardGo(A, door[0] - 0.3, door[2] + 2.2, 30000);
      if (leaving) {
        // Where she was when he started searching the station's house (his encounter and her row, read from Bob's screen).
        const lw = await B.late();
        log(`  Ann left the station's house as the line loaded: ${J({ ok: backA.ok, why: backA.why })}; encounter now ${lw.ward?.encounter} house ${lw.ward?.house}, caught ${J(lw.ward?.caught)}`);
      }
      leaving = null;
      for (let k = 0; k < 4 && !backA.ok; k++) {
        const lw = await A.late();
        log(`  Ann has no way back yet (${backA.why}): encounter ${lw.ward?.encounter} house ${lw.ward?.house}, doors ${J(lw.ward?.doors)}, caught ${J(lw.ward?.caught)}, bridge ${lw.ward?.bridgeLowered}, lift ${lw.ward?.phase} in ${r2((lw.ward?.collectionAt ?? 0) - (lw.hostNow ?? 0))} s`);
        if (!lw.ward || (lw.ward.caught ?? []).includes(lw.me)) break;
        await until(A.late, (x) => x.ward?.encounter === 'idle' || !x.ward, 20000, 250);
        backA = await wardGo(A, door[0] - 0.3, door[2] + 2.2, 30000);
      }
      return backA;
    };
    if (wardCalled) await annCalls();
    let backA = await annBack();
    // PLAY1: back after the car went without her (it came while his search held her in the station's house, and Bob let
    // it go empty): she does what any player does and calls it again. Read from the game's own events: a bell after her
    // last call that took nobody ("empty"). At most two more calls.
    for (let k = 0; wardCalled && backA.ok && k < 2; k++) {
      const x0 = await A.late();
      const arr0 = arrivalAfter(x0, calledAt);
      // The car is there with too little of its wait left for her to walk in, and nobody holds it: let it go first.
      if (x0.ward?.phase === 'boarding' && arr0 && !keeperHolding && arr0.t + 30 - (x0.hostNow ?? 0) < HOLD_MARGIN) {
        await until(A.late, (x) => x.ward?.phase !== 'boarding' || !x.ward, 15000, 200);
      }
      const x1 = await A.late();
      const went = evW(x1, 'bell').filter((e) => e.t > (calledAt ?? 0)).at(0);
      if (!x1.ward || !went || went.outcome !== 'empty') break;
      log(`  Ann was back after the car had gone without her (bell ${J(went)}; Bob at the doors: ${keeper ? await keeper : '-'}); she calls it again`);
      await annCalls();
      backA = await annBack();
    }
    if (!backA.ok) {
      const lw = await A.late();
      finding('Ann could not get back to the Ward lift', `encounter ${lw.ward?.encounter} house ${lw.ward?.house}, doors ${J(lw.ward?.doors)}, caught ${J(lw.ward?.caught)}, at ${J([lw.localBody?.x, lw.localBody?.z].map(r2))}, host time ${lw.hostNow}`);
    }
    log(`  Ann back by the lift: ${J({ ok: backA.ok, why: backA.why })}; waiting for the lift (${wardCalled ? 'called' : r2(la.ward.collectionAt - la.hostNow) + ' s'})`);
    if (rescuerBack) { const bb = await rescuerBack; log(`  Bob back by the lift from the rescue: ${J({ ok: bb.ok, why: bb.why })}`); }
    // The host's panel (Ann is the host): the Reactor's lights hold the game's 45 s (left as is).
    la = await until(A.late, (x) => x.ward?.phase === 'boarding' || !x.ward, liftMinutes * 60000 + 60000, 500);
    lb = await until(B.late, (x) => x.ward?.phase === 'boarding' || !x.ward, 5000, 50);
    if (!la.ward || !lb.ward) throw Object.assign(new Error(), { stop: true, message: `the Ward was over before Ann was back by the lift (A depth ${la.depth}, B depth ${lb.depth}): the rest of the session cannot run` });
    if (wardCalled) {
      // PLAY1: the car that came for her last call (an earlier one may have gone empty).
      const arr = [arrivalAfter(la, calledAt), arrivalAfter(lb, calledAt)];
      check('Ward (called): the car arrives on the same host time on both, as on every floor (no clock line)',
        la.ward.phase === 'boarding' && lb.ward.phase === 'boarding' && arr[0] && arr[1] && arr[0].t === arr[1].t && !evOf(la, 'ward_returned').length,
        `A ${la.ward.phase} ${J(arr[0])}, B ${lb.ward.phase} ${J(arr[1])}, called at ${calledAt}`);
      // PY1: hung after the call (on the way back): the car does not wait. The other boards; the car leaves after the
      // game's 30 s with them alone, and the hung player is left behind: not brought on to the Reactor.
      const hung = la.ward.caught ?? [];
      if (hung.length === 1) {
        const free = hung[0] === la.me ? B : A;
        const freeL = free === A ? la : lb;
        if (free === B && keeper) await keeper; // PLAY1: one walk at a time drives Bob
        await intoCar(free, door[0] + 0.3, door[2] - 1.3, 30000);
        // On DOWN (the right half walking in), as board() stands: a step right until the screen says so.
        await free.cmd('move 0 1 0 0');
        await until(free.state, (x) => x.me?.side === 'down', 3000, 30);
        await free.cmd('stopmove');
        const bellOf = (x) => evW(x, 'bell').filter((e) => e.t > (arr[0]?.t ?? 0)).at(0);
        const gone = await until(free.late, (x) => bellOf(x) != null || x.depth === 7, 40000, 100);
        const bell = bellOf(gone);
        const shut = evW(gone, 'doorsClosed').at(-1);
        // T6C: the bell rings as the doors start to close ("doorsClosing"); its count ("bell") comes at the shut.
        // FIX41: if Bob was holding the doors for Ann when she was taken, the bell is late by exactly the time held
        // (sim/run.gd: the boarding clock stands while the doors are held); counted from the host's holdChanged events.
        const held = heldSeconds(evW(gone, 'holdChanged'), arr[0]?.t ?? 0, bell?.t ?? 0);
        check('Ward (PY1): a crewmate still hung when the car leaves is left: the bell 30 s after the car came, without them',
          bell && arr[0] && Math.abs((evW(gone, 'doorsClosing').filter((e) => e.t > (arr[0]?.t ?? 0)).at(0) ?? bell).t - arr[0].t - 30 - held) < 1.0 && shut && !(shut.aboard ?? []).includes(hung[0]) && (shut.aboard ?? []).includes(freeL.me),
          `hung ${hung[0]}; arrived ${arr[0]?.t}, bell ${J(bell)}, doors held ${r2(held)} s, doors ${J(shut)}`);
        // (The screens' event lists do not keep "leftBehind"; the hung player's own status on floor 7 is the check.)
        const down = await until(free.late, (x) => x.depth === 7, 75000, 150);
        const hungC = free === A ? B : A;
        const hs = await until(hungC.state, (x) => x.depth === 7, 60000, 150);
        check('Ward (PY1): the hung crewmate is left behind as anyone not aboard (not brought on to the Reactor: left behind on their own screen there)',
          down.depth === 7 && hs.me?.status === 'leftBehind',
          `rider at depth ${down.depth}, the hung player's own status on floor 7: ${hs.me?.status}`);
        throw Object.assign(new Error(), { stop: true, message: `a crewmate (${hung[0]}) was caught on the way back and left in the web, so the Reactor part (which needs both) does not run` });
      }
    } else {
      const ret = [evOf(la, 'ward_returned')[0], evOf(lb, 'ward_returned')[0]];
      check('Ward: the lift returns on the same host time on both', la.ward.phase === 'boarding' && lb.ward.phase === 'boarding' && ret[0] && ret[1] && ret[0].t === ret[1].t && Math.abs(ret[0].t - la.ward.collectionAt) < 1e-6,
        `A ${la.ward.phase} t ${ret[0]?.t}, B ${lb.ward.phase} t ${ret[1]?.t}, collectionAt ${la.ward.collectionAt}, departAt A ${la.ward.departAt} B ${lb.ward.departAt}`);
      const lm = [evOf(la, 'ward_last_minute'), evOf(lb, 'ward_last_minute')];
      check(liftMinutes > 1 ? 'Ward: the one-minute reminder, the same host time on both, a minute before the return' : 'Ward: at a one-minute return there is no separate one-minute reminder (on both)',
        liftMinutes > 1 ? lm[0].length === 1 && J(lm[0]) === J(lm[1]) && Math.abs(lm[0][0].t - (la.ward.collectionAt - 60)) < 1e-6 : lm[0].length === 0 && lm[1].length === 0,
        `A ${J(lm[0])} B ${J(lm[1])}, collectionAt ${la.ward.collectionAt}`);
    }
    const wardOrder = (x) => (x.events ?? []).filter((e) => String(e.type).startsWith('ward_')).map((e) => [e.type, e.t]);
    check('Ward: the same Ward events in the same order on both screens', J(wardOrder(la)) === J(wardOrder(lb)), `A ${J(wardOrder(la))} B ${J(wardOrder(lb))}`);
    // FX1: after a cut-down in the far house, back to the parlour beside the lift first (the route straight from the
    // house into the car ran past the route search's 12 s), then in.
    if (wardCalled) {
      const [la0, lb0] = [await A.late(), await B.late()];
      const far = (lw) => Math.hypot((lw.localBody?.x ?? 0) - door[0], (lw.localBody?.z ?? 0) - door[2]) > 8;
      if (far(la0) || far(lb0)) {
        const back = await Promise.all([far(la0) ? wardGo(A, door[0] - 0.3, door[2] + 2.2, 60000) : { ok: true, near: true }, far(lb0) ? wardGo(B, door[0] + 0.3, door[2] + 2.2, 60000) : { ok: true, near: true }]);
        log(`  back to the parlour from the far house: Ann ${J({ ok: back[0].ok, why: back[0].why })} from ${J([la0.localBody?.x, la0.localBody?.z].map(r2))}, Bob ${J({ ok: back[1].ok, why: back[1].why })} from ${J([lb0.localBody?.x, lb0.localBody?.z].map(r2))}`);
      }
    }
    // WC1: called, the car is every floor's: DOWN is the right half walking in (x past the doors' middle).
    const inA = intoCar(A, door[0] + (wardCalled ? 0.3 : -0.25), door[2] - 1.3, 30000);
    // PLAY1: Bob walks in only once the keeper (who may be stepping in and holding the doors for Ann) is done with him:
    // two walks driving one player at once left him on the landing as the doors closed (play1-late-2.log).
    const inB = (keeper ?? Promise.resolve()).then(() => intoCar(B, door[0] + (wardCalled ? 0.3 : 0.25), door[2] - (wardCalled ? 2.1 : 1.9), 30000));
    const [ia, ib] = await Promise.all([inA, inB]);
    if (keeper) log(`  Bob at the doors: ${await keeper}`);
    [la, lb] = [await until(A.late, (x) => x.ward == null || x.ward.phase === 'departed' || x.depth === 7, 90000, 100), await B.late()];
    if (wardCalled) {
      // PLAY1: the bell of the car that came for her last call (an earlier car may have gone empty).
      const bells = [evW(la, 'bell').filter((e) => e.t > (calledAt ?? 0))[0], evW(lb, 'bell').filter((e) => e.t > (calledAt ?? 0))[0]];
      const shut = [evW(la, 'doorsClosed').at(-1), evW(lb, 'doorsClosed').at(-1)];
      check('Ward (called): both on DOWN, the same bell on both, and the car rides on with both aboard',
        bells[0] && bells[1] && J(bells[0]) === J(bells[1]) && bells[0].outcome === 'ride' && shut[0] && J(shut[0].aboard?.slice().sort()) === J([la.me, lb.me].sort()),
        `in: Ann ${ia.ok} Bob ${ib.ok}; bell A ${J(bells[0])} B ${J(bells[1])}; doors ${J(shut[0])}`);
    } else {
      const closedA = evOf(la, 'ward_closed')[0];
      const closedB = evOf(lb, 'ward_closed')[0];
      check('Ward: both board, the lift closes with both aboard on both screens', closedA && closedB && closedA.t === closedB.t && J(closedA.boarded?.slice().sort()) === J([la.me, lb.me].sort()),
        `in: Ann ${ia.ok} Bob ${ib.ok}; closed A ${J(closedA)} B ${J(closedB)}`);
    }
    // ---------------- The Reactor.
    [la, lb] = [await until(A.late, (x) => x.depth === 7 && x.reactor && x.station, 90000, 150), await until(B.late, (x) => x.depth === 7 && x.reactor && x.station, 30000, 100)];
    check('Reactor: both ride on to floor 7, a native station drawn by the main game', la.depth === 7 && lb.depth === 7 && la.reactor?.native === true && lb.reactor?.native === true && la.place === 'reactor',
      `A depth ${la.depth} place ${la.place} native ${la.reactor?.native}; B depth ${lb.depth} native ${lb.reactor?.native}`);
    const anch = (x) => ({ seed: x.reactor.seed, fuseAt: x.reactor.fuseAt, tapeAt: x.reactor.tapeAt, seats: x.reactor.seats, station: x.station });
    check('Reactor: the same plan and anchors on both (seed, fuse spot, cabinet, plinth, the four)', J(anch(la)) === J(anch(lb)),
      `seed ${la.reactor.seed}/${lb.reactor.seed}, fuse ${J(la.reactor.fuseAt)}/${J(lb.reactor.fuseAt)}, cabinet ${J(la.station?.cabinet?.at)}, bodies ${J((la.station?.bodies ?? []).map((b) => b.at))}`);
    const pr = await sameTick(A, B);
    check('Reactor: the four lie in the same poses on both (same tick)', pr.gap === 0 && J(pr.a.reactor.crew) === J(pr.b.reactor.crew) && la.reactor.power === 0, `ticks ${pr.a.tick}/${pr.b.tick}, power ${la.reactor.power}`);
    // PL2: the crew plays it as a crew would. Bob takes the tape off the table at once (it can be taken any time) and
    // waits in the cable crawl (creep only: the four never enter it). Ann starts the hold, waits by the fuse, takes it
    // at the cut, sprints it to the cabinet, calls the lift and goes to ground in the crawl's other end. When the car
    // is in, Bob carries the tape out through the gallery while Ann draws from the hall side. A downed player is
    // healed only once no standing body is near them. What the four do to the crew is reported (FINDING), never a
    // failure: the checks are that the two screens and the host agree.
    const st = la.station;
    const fuse = la.reactor.fuseAt;
    const tape = la.reactor.tapeAt;
    const cab = st.cabinet.at;
    const crawlSet = new Set((st.crawl ?? []).map((c) => `${c[0]},${c[1]}`));
    const mouths = (st.crawl_mouths ?? []).map((m) => {
      const inA = crawlSet.has(`${m[0]},${m[1]}`);
      return { out: inA ? [m[2], m[3]] : [m[0], m[1]], in: inA ? [m[0], m[1]] : [m[2], m[3]] };
    });
    const deeper = (m) => { // a crawl cell next to the mouth's crawl cell, away from the mouth
      for (const [dx, dz] of [[0, -1], [0, 1], [-1, 0], [1, 0]]) {
        const c = [m.in[0] + dx, m.in[1] + dz];
        if (crawlSet.has(`${c[0]},${c[1]}`) && (c[0] !== m.out[0] || c[1] !== m.out[1])) return c;
      }
      return m.in;
    };
    const [hatch, opening] = [mouths[0], mouths[1]];
    const deeper2 = (m) => { const d = deeper(m); return deeper({ in: d, out: m.in }); };
    crawlCells = crawlSet;
    log(`  Reactor plan: tape ${J(tape)}, fuse ${J(fuse)}, cabinet ${J(cab)}, crawl ${crawlSet.size} cells, gallery hatch ${J(hatch)}, hall opening ${J(opening)}`);
    await stepOut([A, B]);
    const land = st.landing;
    const hall = st.hall;
    const hx = land[0] + land[2] / 2;
    const hz = Math.max(hall[1] + 1, land[1] - 3);
    // Bob takes the tape before anything moves.
    const bobTape = (async () => {
      let s = await drive(B, tape[0], tape[2], 1.4);
      for (let k = 0; k < 2 && s.me?.status === 'ok' && Math.hypot(s.me.x - tape[0], s.me.z - tape[2]) > 1.4; k++) s = await drive(B, tape[0], tape[2], 1.4);
      log(`  Bob at the tape's table: ${r2(Math.hypot(s.me?.x - tape[0], s.me?.z - tape[2]))} m from it`);
      for (let k = 0; k < 4 && (await B.late()).reactor?.cassetteHolder !== (await B.late()).me; k++) await press(B, 300);
      return until(B.late, (x) => x.reactor?.cassetteHolder === x.me, 2000, 50);
    })();
    const annIn = drive(A, hx, hz, 0.8);
    const [lt] = await Promise.all([bobTape, annIn]);
    check('Reactor: Bob takes the tape from the table (the same holder on Ann\'s screen)', lt.reactor?.cassetteHolder === lt.me && (await until(A.late, (x) => x.reactor?.cassetteHolder === lt.me, 1500, 50)).reactor?.cassetteHolder === lt.me,
      `holder ${lt.reactor?.cassetteHolder}, Bob ${lt.me}; Bob's screen ${J(lt.localBody)}, the host's row for him ${J(lt.hostBody)} (${r2(Math.hypot((lt.hostBody?.x ?? NaN) - tape[0], (lt.hostBody?.z ?? NaN) - tape[2]))} m from the tape), prompt "${lt.prompt}", collected ${lt.reactor?.collected ?? lt.reactor?.cassette}`);
    // The hold starts when the first player on their feet passes the landing (sim/station_floor.gd step: the event
    // "powerHold" with t and len). PL3: Ann is on her way into the hall by now; should she not be on her feet here (left
    // on the Ward, say) it is Bob's walk to the crawl that starts it, later: wait for it as long as a cut can take.
    [la, lb] = [await until(A.late, (x) => evOf(x, 'powerHold').length > 0, 60000, 100), await until(B.late, (x) => evOf(x, 'powerHold').length > 0, 3000, 100)];
    const hold = [evOf(la, 'powerHold')[0], evOf(lb, 'powerHold')[0]];
    check('Reactor: the lights hold once someone passes the landing, the same host event on both', hold[0] && hold[1] && hold[0].t === hold[1].t && hold[0].len === hold[1].len,
      `A ${J(hold[0])} B ${J(hold[1])}`);
    // Ann to the fuse, Bob into the crawl by the gallery hatch, both before the cut.
    const [fa, bc] = await Promise.all([drive(A, fuse[0], fuse[2], 1.2), intoCrawl(B, hatch, deeper2(hatch))]);
    log(`  before the cut: Ann ${r2(Math.hypot(fa.me?.x - fuse[0], fa.me?.z - fuse[2]))} m from the fuse; Bob in the crawl ${bc.inCrawl} at ${J([bc.s.me?.x, bc.s.me?.z].map(r2))}`);
    [la, lb] = [await until(A.late, (x) => evOf(x, 'powerCut').length > 0, 70000, 60), await until(B.late, (x) => evOf(x, 'powerCut').length > 0, 3000, 50)];
    const cut = [evOf(la, 'powerCut')[0], evOf(lb, 'powerCut')[0]];
    check('Reactor: the power cuts on the same host tick on both, the hold after it started', cut[0] && cut[1] && cut[0].t === cut[1].t && hold[0] && Math.abs(cut[0].t - hold[0].t - hold[0].len) <= 0.051 && la.reactor.power === 1 && lb.reactor.power === 1,
      `cut A t ${cut[0]?.t} B t ${cut[1]?.t}, hold from ${hold[0]?.t} for ${hold[0]?.len} s, power A ${la.reactor.power} B ${lb.reactor.power}`);
    // A third client joins now (not in --quick).
    const cJoin = quick ? Promise.resolve(null) : joinRoom('C', P.C, url, 'Cy').catch((e) => { log(`  Cy could not join: ${e.message}`); return null; });
    if (quick) skip('late joiner (Cy)', '--quick=1 leaves the third client out');
    // Ann takes the fuse at once.
    const annAtCut = (await A.state()).me;
    if (annAtCut?.status !== 'ok') {
      // PL3: what the game did to her (left on the Ward, caught, down) is a finding; the screens still must agree.
      finding('Ann was not on her feet at the cut, so she could not take the fuse', `Ann ${annAtCut?.status} at ${J([annAtCut?.x, annAtCut?.z].map(r2))}`);
      const [ha, hb] = [await A.late(), await B.late()];
      check('Reactor: the fuse holder at the cut is the same on both screens', ha.reactor?.holder === hb.reactor?.holder, `holder A ${ha.reactor?.holder} B ${hb.reactor?.holder}`);
    } else {
      for (let k = 0; k < 6 && (await A.late()).reactor?.holder !== la.me; k++) await press(A, 250);
      const fz = await until(A.late, (x) => x.reactor?.holder === x.me, 1500, 50);
      const fzB = await until(B.late, (x) => x.reactor?.holder === fz.me, 1500, 50);
      check('Reactor: Ann takes the fuse at the cut (the host\'s holder, the same on Bob\'s screen)', fz.reactor?.holder === fz.me && fzB.reactor?.holder === fz.me,
        `holder A ${fz.reactor?.holder} B ${fzB.reactor?.holder}, Ann ${fz.me}, ${r2((fz.hostNow ?? 0) - (cut[0]?.t ?? 0))} s after the cut`);
    }
    [la, lb] = [await until(A.late, (x) => evOf(x, 'stationStir').length > 0, 8000, 50), await until(B.late, (x) => evOf(x, 'stationStir').length > 0, 3000, 50)];
    const stir = [evOf(la, 'stationStir')[0], evOf(lb, 'stationStir')[0]];
    const stands = evOf(la, 'bodyStands');
    check('Reactor: the four stir, the same host event on both, before any of them stands (heard before it reaches anyone)', stir[0] && stir[1] && stir[0].t === stir[1].t && (stands.length === 0 || stands[0].t > stir[0].t),
      `stir A ${J(stir[0])} B ${J(stir[1])}, first stands ${stands[0]?.t}`);
    // To the cabinet at a sprint, and the fuse in.
    const medic = startMedic([A, B]);
    let atCab = await drive(A, cab[0], cab[2], 1.3, { sprint: true });
    for (let k = 0; k < 6 && atCab.me?.status === 'ok' && evOf(await A.late(), 'powerRestored').length === 0; k++) { await press(A, 250); atCab = await A.state(); }
    [la, lb] = [await until(A.late, (x) => evOf(x, 'powerRestored').length > 0, 3000, 50), await B.late()];
    lb = await until(B.late, (x) => evOf(x, 'powerRestored').length > 0 || evOf(la, 'powerRestored').length === 0, 3000, 50);
    const rest = [evOf(la, 'powerRestored')[0], evOf(lb, 'powerRestored')[0]];
    if (rest[0] || rest[1]) {
      check('Reactor: power restored at the cabinet, the same host event on both', rest[0] && rest[1] && rest[0].t === rest[1].t && la.reactor.power === 2 && lb.reactor.power === 2,
        `A ${J(rest[0])} B ${J(rest[1])}, power ${la.reactor.power}/${lb.reactor.power}, ${r2((rest[0]?.t ?? 0) - (cut[0]?.t ?? 0))} s after the cut`);
    } else finding('the power was not restored', `Ann ${atCab.me?.status} at ${J([atCab.me?.x, atCab.me?.z].map(r2))}, ${r2(Math.hypot(atCab.me?.x - cab[0], atCab.me?.z - cab[2]))} m from the cabinet; fuse holder ${la.reactor?.holder}; catches ${J(evOf(la, 'caught').map((e) => [e.playerId, e.t]))}`);
    // Cy, joined after the cut.
    C = await cJoin;
    if (C) {
      const lc = await C.late();
      const sc = await C.state();
      const pc = await sameTick(A, C, 30);
      const sameAll = pc.a.reactor && pc.b.reactor && pc.a.reactor.power === pc.b.reactor.power && pc.a.reactor.holder === pc.b.reactor.holder && J(pc.a.reactor.crew) === J(pc.b.reactor.crew);
      check('late joiner: Cy, joined after the cut, sees the same power state, fuse holder and bodies as Ann', sameAll,
        `Cy screen ${scr(sc).screen} "${scr(sc).line}", Cy's block ${lc.reactor ? `power ${lc.reactor.power} holder ${lc.reactor.holder}` : J(lc).slice(0, 120)}; ticks Ann ${pc.a.tick} Cy ${pc.b.tick}`);
      // LJ1: the server admits only a late joiner who has readied (server/room.gd _ready_up sets the host's admit_only
      // to the ready players; net/host.gd _admit takes no one else), as on floors 1 to 5 (tools/play_ready.mjs readies
      // Cy too). Without this Cy waits on Ready-up for ever, whatever the floor.
      check('late joiner: Cy gets Ready-up with THE CREW IS ON FLOOR 7. YOU JOIN AT THE NEXT STOP.', scr(sc).screen === 'lobby' && scr(sc).line === 'THE CREW IS ON FLOOR 7. YOU JOIN AT THE NEXT STOP.' && !inGame(sc),
        `screen ${scr(sc).screen} "${scr(sc).line}", in game ${inGame(sc)}`);
      await C.cmd('ready');
      const cr = await until(C.state, (s) => scr(s).ready === true, 5000, 100);
      check('late joiner: Cy readies and still waits on the Reactor (no stop mid-floor)', scr(cr).ready === true && !inGame(cr) && scr(cr).screen === 'lobby', `screen ${scr(cr).screen}, ready ${scr(cr).ready}, in game ${inGame(cr)}`);
    }
    // The call, by whoever is on their feet with the power back (Ann is beside the landing), then to ground.
    let called = { ok: false, why: 'power not restored' };
    if (rest[0]) {
      const caller = (await A.state()).me?.status === 'ok' ? A : B;
      const cs0 = (await caller.state()).me;
      if (cs0 && cellKeyIn(cs0.x, cs0.z)) await outOfCrawl(caller, hatch);
      called = await callLift(caller, 30000).catch((e) => ({ ok: false, why: String(e) }));
      if (called.ok) {
        const pa = (await A.late()).phase;
        const pb = (await B.late()).phase;
        check('Reactor: the lift is called with the power back (the same lift phase on both screens)', ['coming', 'arriving', 'boarding'].includes(pa) && pa === pb,`${caller.label} called; A ${pa} B ${pb}`);
      } else finding('the lift could not be called', J(called));
    }
    // To ground in the crawl by the gallery hatch (beside the switch room), whoever made the call; Bob is deeper in.
    for (const c of [A, B]) {
      const me = (await c.state()).me;
      if (me?.status === 'ok' && !cellKeyIn(me.x, me.z)) {
        const ac = await intoCrawl(c, hatch, deeper(hatch), { sprint: true });
        log(`  ${c.label} to the crawl by the gallery hatch: in ${ac.inCrawl}, status ${ac.s.me?.status}`);
      }
    }
    // Wait for the car (or for the crew to be gone).
    const wait = await until(async () => ({ ...(await A.late()), b: await B.state(), a: await A.state() }),
      (x) => x.phase === 'boarding' || (x.a.me?.status !== 'ok' && x.b.me?.status !== 'ok' && x.a.me?.status !== 'down' && x.b.me?.status !== 'down') || x.depth !== 7, called.ok ? 120000 : 5000, 250);
    log(`  the car: phase ${wait.phase}, Ann ${wait.a.me?.status}, Bob ${wait.b.me?.status}`);
    if (wait.phase === 'boarding') {
      // Bob carries the tape out through the gallery; Ann comes out of the hall side and boards behind him.
      // Ann (nearer the hatch) out first and draws; Bob with the tape behind her.
      const goAnn = (async () => { if ((await A.state()).me?.status !== 'ok') return null; await outOfCrawl(A, hatch); return boardRun(A); })();
      await sleep(1500);
      const goBob = (async () => { if ((await B.state()).me?.status !== 'ok') return null; await outOfCrawl(B, hatch); return boardRun(B); })();
      const [rb, ra] = await Promise.all([goBob, goAnn]);
      log(`  boarding: Bob ${J(rb)}, Ann ${J(ra)}`);
    }
    medic.stop = true;
    await medic.done;
    // Up, or not: both screens must agree on where the run went.
    [la, lb] = [await until(A.late, (x) => x.depth !== 7, wait.phase === 'boarding' ? 90000 : 20000, 200), await until(B.late, (x) => x.depth !== 7, 20000, 100)];
    const ext = [evOf(la, 'tapeExtracted')[0], evOf(lb, 'tapeExtracted')[0]];
    const [fa2, fb2] = [await A.state(), await B.state()];
    check('Reactor: both screens agree where the run went after the Reactor (the same depth on both)', la.depth === lb.depth, `depth A ${la.depth} B ${lb.depth}, phase A ${la.phase} B ${lb.phase}; Ann ${fa2.me?.status} Bob ${fb2.me?.status}`);
    if (la.depth === 0) log(`  FINDING (reported, not a failure): the crew rode up to the prison (Ann ${fa2.me?.status}, Bob ${fb2.me?.status})`);
    else finding('the crew did not ride up from the Reactor', `depth A ${la.depth} B ${lb.depth}, phase ${la.phase}, Ann ${fa2.me?.status} Bob ${fb2.me?.status}`);
    if (ext[0] || ext[1]) {
      check('Reactor: the tape carried out is recorded (the same event on both, the archive has it)', ext[0] && ext[1] && ext[0].t === ext[1].t && la.reactor?.extracted !== false && (la.reactor?.archive?.recovered ?? true) === true,
        `A ${J(ext[0])} B ${J(ext[1])}, extracted ${la.reactor?.extracted}, archive ${J(la.reactor?.archive)}`);
    } else finding('the tape was not carried out', `holder at the end ${la.reactor?.cassetteHolder ?? '(no block)'}; depth ${la.depth}`);
    // The run's catches, downs and heals, in order, on both screens.
    const lateOrder = (x) => (x.events ?? []).filter((e) => ['powerHold', 'powerCut', 'stationStir', 'bodyStands', 'fuseTaken', 'fuseDropped', 'powerRestored', 'tapeTaken', 'tapeDropped', 'tapeExtracted', 'caught', 'downed', 'healed', 'out'].includes(e.type)).map((e) => [e.type, e.t, e.playerId ?? e.seat ?? '']);
    check('Reactor: the same Reactor events in the same order on both screens (stir, stands, fuse, tape, catches, downs, heals)', lateOrder(la).length > 3 && J(lateOrder(la)) === J(lateOrder(lb)),
      `${lateOrder(la).length} events on A, ${lateOrder(lb).length} on B${J(lateOrder(la)) === J(lateOrder(lb)) ? '' : `; A ${J(lateOrder(la))} B ${J(lateOrder(lb))}`}`);
    const catches = evOf(la, 'caught').map((e) => ({ who: e.playerId, t: e.t, afterCut: +(e.t - (cut[0]?.t ?? 0)).toFixed(2) }));
    if (catches.length) finding(`${catches.length} catch(es) on the Reactor`, `${J(catches)}; heals ${J(evOf(la, 'healed').map((e) => [e.playerId, e.t]))}; outs ${J(evOf(la, 'out').map((e) => [e.playerId, e.t]))}; medic ${J(medic.log)}`);
    if (C && (la.depth === 7 || !(fa2.me?.status === 'ok' || fb2.me?.status === 'ok'))) skip('late joiner: Cy admitted at the next stop', `the run did not go on with anyone on their feet (depth ${la.depth}, Ann ${fa2.me?.status}, Bob ${fb2.me?.status})`);
    else if (C) {
      const sc = await until(C.state, inGame, 30000, 200);
      check('late joiner: Cy is admitted at the next stop', inGame(sc), `screen ${scr(sc).screen}, depth ${sc.depth}`);
    }
  } catch (e) {
    if (e?.stop) finding('the main session stopped early', e.message);
    else check('main: the session ran to the end', false, String(e?.stack ?? e));
  } finally {
    await stopSplits();
    splitChecks();
    const errors = [...(A?.g.lines ?? []), ...(B?.g.lines ?? []), ...(C?.g.lines ?? []), ...srv.lines].filter((x) => /SCRIPT ERROR|ERROR: .*\.gd/.test(x));
    check('main: no script errors on the server or the clients', errors.length === 0, errors.slice(0, 4).join(' | '));
    if (saveLogs) {
      mkdirSync(saveLogs, { recursive: true });
      writeFileSync(join(saveLogs, `main-server-${port}.log`), srv.lines.join('\n'));
      for (const c of [A, B, C]) if (c) writeFileSync(join(saveLogs, `main-${c.label}-${port}.log`), c.g.lines.join('\n'));
    }
    for (const c of [A, B, C]) if (c) await c.close();
    srv.p.kill();
  }
}

// ======================================================================================================
/** PL3: a `reactor_place=0` server's floor 7 on a build with no old Reactor room: the screen printed FLOOR MEDIA
 * MISSING (never FLOOR ENTERED: no old room may be swapped in), the main scene is still on its game screen (with the
 * line main.gd floor_media_line puts on it; the old overlay's floor has no level drawn) and this client's newest
 * snapshot is the host's floor 7: it is still in the room. After the old Ward's hand back the main scene opens a new
 * test channel, so the line is opened again when it answers {}. */
async function stillInRoom(c, said) {
  const missing = /FLOOR MEDIA MISSING reactor/.test(said ?? '');
  const entered = c.g.lines.some((x) => /FLOOR ENTERED reactor/.test(x));
  let l = await c.late();
  if (l.depth === undefined) { await c.reconnect().catch(() => {}); l = await until(c.late, (x) => x.depth === 7, 15000, 200); }
  const s = await c.state();
  return { ok: missing && !entered && scr(s).screen === 'game' && l.depth === 7 && !c.g.exited,
    detail: `media missing ${missing}, an old room swapped in ${entered}, screen ${scr(s).screen}, the client's snapshot at depth ${l.depth} phase ${l.phase} (reactor block ${l.reactor ? 'there' : 'none'}), process running ${!c.g.exited}` };
}

async function fallbackA() {
  const url = `ws://127.0.0.1:${P.fa}`;
  const srv = server(P.fa, 'fallbackA', ['ward_place=0', 'reactor_place=0']);
  await until(async () => srv.lines.join('\n'), (t) => t.includes('listening on') || srv.exited, 40000);
  if (!check('fallback A: the server starts with ward_place=0 reactor_place=0', srv.lines.join('\n').includes('listening on'))) return;
  let F = null;
  try {
    F = await joinRoom('F', P.fa1, url, 'Fay', ['ward_handed_walk=1']);
    await setLift(F, null, 'fallback A');
    await F.cmd('ready');
    await until(F.state, inGame, 40000);
    await F.cmd('click');
    await until(F.state, (s) => s.phase === 'unloading' && s.client?.doors > 0.95, 40000);
    await stepOut([F]);
    await until(F.state, (s) => s.phase === 'away', 25000, 100);
    const called = await callLift(F, 40000);
    await until(F.state, (s) => s.phase === 'boarding', 120000, 200);
    await board(F, 'down');
    const t = Date.now();
    while (Date.now() - t < 120000 && !F.g.lines.some((x) => /FLOOR ENTERED ward|FLOOR MEDIA MISSING/.test(x))) await sleep(200);
    await sleep(3000);
    const entered = F.g.lines.find((x) => /FLOOR ENTERED ward/.test(x));
    const ready = F.g.lines.find((x) => /WARD REVIEW READY/.test(x));
    check('fallback A: floor 6 hands over to the old Ward scene (FLOOR ENTERED ward), which joins the same room', called.ok && entered && ready && /playing=true/.test(ready),
      `call ${J(called)}; "${entered ?? 'no FLOOR ENTERED'}"; "${ready ?? 'no WARD REVIEW READY'}"`);
    check('fallback A: no native Ward drawn in the main scene', !F.g.lines.some((x) => /FLOOR NATIVE ward/.test(x)), F.g.lines.filter((x) => /FLOOR NATIVE/.test(x)).join(' | '));
    // PL2: the old Ward's test walk (client/ward/review.gd, ward_handed_walk=1 with auto=1): out of the lift, back in
    // when it returns; then the main game takes the room back. PL3: on floor 7 the old Reactor room is not in the game
    // (IP1), so the main game says so and keeps her in the room (main.gd _enter_floor).
    const seen = (re, ms) => until(async () => F.g.lines.find((x) => re.test(x)) ?? null, (x) => x !== null, ms, 250);
    const walk = await seen(/WARD REVIEW TEST WALK/, 5000);
    const away = await seen(/WARD REVIEW STATE .*phase=away/, 30000);
    const m = /collectionAt=([\d.]+)/.exec(away ?? '');
    const boarding = await seen(/WARD REVIEW STATE .*phase=boarding/, liftMinutes * 60000 + 60000);
    const result = await seen(/WARD REVIEW RESULT .*outcome=/, 60000);
    const reactor = await seen(/FLOOR ENTERED reactor|FLOOR MEDIA MISSING reactor/, 90000);
    check('fallback A: Fay walks out of the old Ward\'s lift, it leaves and returns on its clock, she boards',
      walk && away && boarding && /outcome=aboard/.test(result ?? ''), `"${walk}" / "${away}" / "${boarding}" / "${result}"`);
    const stay = await stillInRoom(F, reactor);
    check('fallback A: the old Ward hands the room back to the main game; on floor 7 the old Reactor room is not in this build by design (no packs), so the game says so and keeps Fay in the room (FLOOR MEDIA MISSING reactor, still on floor 7)',
      stay.ok, `"${reactor ?? F.g.lines.filter((x) => /FLOOR/.test(x)).join(' | ')}" (collectionAt ${m?.[1]}); ${stay.detail}`);
  } catch (e) {
    check('fallback A: ran to the end', false, String(e?.stack ?? e));
  } finally {
    const errors = [...(F?.g.lines ?? []), ...srv.lines].filter((x) => /SCRIPT ERROR|ERROR: .*\.gd/.test(x));
    check('fallback A: no script errors', errors.length === 0, errors.slice(0, 4).join(' | '));
    if (F) await F.close();
    srv.p.kill();
  }
}

async function fallbackB() {
  const url = `ws://127.0.0.1:${P.fb}`;
  const srv = server(P.fb, 'fallbackB', ['reactor_place=0', 'ward_call=0']);   // WC1: the Ward's lift on its clock (else it comes only when called)
  await until(async () => srv.lines.join('\n'), (t) => t.includes('listening on') || srv.exited, 40000);
  if (!check('fallback B: the server starts with reactor_place=0', srv.lines.join('\n').includes('listening on'))) return;
  let G = null;
  try {
    G = await joinRoom('G', P.fb1, url, 'Gus');
    await setLift(G, null, 'fallback B');
    const l = await rideToWard([G], 'fallback B');
    const lg = await until(G.late, (x) => x.wardModel, 20000);
    const door = lg.wardModel.liftDoor;
    const out = await wardGo(G, door[0], door[2] + 2.6, 20000);
    const away = await until(G.late, (x) => x.ward?.phase === 'away', 5000, 50);
    check('fallback B: the native Ward on floor 6, Gus walks out, the lift leaves', l.ward?.native === true && out.ok && away.ward?.phase === 'away', `native ${l.ward?.native}, out ${out.ok}, phase ${away.ward?.phase}`);
    await until(G.late, (x) => x.ward?.phase === 'boarding', liftMinutes * 60000 + 60000, 500);
    const back = await wardGo(G, door[0], door[2] - 1.4, 30000);
    const t = Date.now();
    while (Date.now() - t < 150000 && !G.g.lines.some((x) => /FLOOR ENTERED reactor|FLOOR MEDIA MISSING reactor/.test(x))) await sleep(250);
    const said = G.g.lines.find((x) => /FLOOR ENTERED reactor|FLOOR MEDIA MISSING reactor/.test(x));
    const stay = await stillInRoom(G, said);
    check('fallback B: on floor 7 the old Reactor room is not in this build by design (no packs), so the game says so and keeps Gus in the room (FLOOR MEDIA MISSING reactor, still on floor 7)',
      back.ok && stay.ok, `boarded ${back.ok}; "${said ?? G.g.lines.filter((x) => /FLOOR/.test(x)).join(' | ')}"; ${stay.detail}`);
  } catch (e) {
    check('fallback B: ran to the end', false, String(e?.stack ?? e));
  } finally {
    const errors = [...(G?.g.lines ?? []), ...srv.lines].filter((x) => /SCRIPT ERROR|ERROR: .*\.gd/.test(x));
    check('fallback B: no script errors', errors.length === 0, errors.slice(0, 4).join(' | '));
    if (G) await G.close();
    srv.p.kill();
  }
}

// ======================================================================================================
/** PY1, its own short scenario (server on P+10, clients on P+11 and P+12): the owner, 21 Nov, "Car can come back while
 * some are still strung up. Act as if they didn't make it to the elevator car which is what happened." Ivy works a winch
 * in a house that is neither the parlour nor the station's and stays there until his hand takes her; once she hangs,
 * Hal calls the car at the station (and walks straight out), boards on DOWN, and the car leaves after the game's 30 s of
 * boarding without her; on floor 7 her own screen has her left behind. Every wait is on the screens' state. */
async function hungScenario() {
  const url = `ws://127.0.0.1:${P.hs}`;
  const srv = server(P.hs, 'hung', []);
  await until(async () => srv.lines.join('\n'), (t) => t.includes('listening on') || srv.exited, 40000);
  if (!check('hung: the server starts', srv.lines.join('\n').includes('listening on'))) return;
  let H = null; let I = null;
  try {
    H = await joinRoom('H', P.hs1, url, 'Hal');
    I = await joinRoom('I', P.hs2, url, 'Ivy');
    await until(H.state, (s) => (scr(s).people ?? []).length >= 2, 20000);
    await rideToWard([H, I], 'hung');
    let [lh, li] = [await until(H.late, (x) => x.wardModel, 20000), await until(I.late, (x) => x.wardModel, 20000)];
    if (lh.ward?.extras?.called !== true) { skip('hung: a crewmate still hung when the car leaves', 'the Ward lift is on its clock'); return; }
    const door = lh.wardModel.liftDoor;
    const hal = lh.me; const ivy = li.me;
    await Promise.all([wardGo(H, door[0] - 0.3, door[2] + 2.6, 20000), wardGo(I, door[0] + 0.5, door[2] + 2.6, 20000)]);
    await until(H.late, (x) => x.ward?.phase === 'away', 8000, 50);
    const stationHouse = lh.ward.extras.stationHouse;
    quietFor(H, lh); quietFor(I, lh);
    const isHung = (x) => (x.ward?.caught ?? []).includes(ivy);
    // Ivy goes into the ground floor of a far house (a hang point stands in each one's entry, sim/ward/state.gd), away
    // from the station and the lift, and runs on the spot there: a sprint is heard on a house's floors. Once his hand
    // is searching she stands still in that room until it takes her.
    const st0 = lh.ward.extras.station;
    const pts = (lh.ward.extras.hangPoints ?? []).map((q) => ({ q, d: Math.min(flat(q, st0), flat(q, door)) })).sort((a, b) => b.d - a.d);
    for (const { q } of pts) {
      if (isHung(await H.late())) break;
      const go = await wardGo(I, q[0], q[2], 90000, 0.6);
      log(`  hung: Ivy to the entry at ${J(q)}: ${J({ ok: go.ok, why: go.why })}`);
      if (!go.ok) continue;
      for (let k = 0; k < 3 && !isHung(await H.late()); k++) {
        const t0 = Date.now();
        while (Date.now() - t0 < 6000 && !['searching'].includes((await H.late()).ward?.encounter) && !isHung(await H.late())) {
          await approach(I, q[0] + 0.8, q[2], 0.3, '1', 600);
          await approach(I, q[0], q[2], 0.3, '1', 600);
        }
        const lw = await until(H.late, (x) => isHung(x) || x.ward?.encounter === 'searching', 8000, 100);
        log(`  hung: Ivy ran on the spot (${k + 1}): encounter ${lw.ward?.encounter} house ${lw.ward?.house}, caught ${J(lw.ward?.caught)}`);
        await until(H.late, (x) => isHung(x) || x.ward?.encounter === 'idle', 40000, 150);
      }
    }
    lh = await H.late();
    if (!check('hung: Ivy, running on the spot in a far house, is taken by his hand (the scenario needs a hung crewmate)', isHung(lh), `encounter ${lh.ward?.encounter}, caught ${J(lh.ward?.caught)}`)) return;
    const web = await until(H.late, (x) => (x.ward?.extras?.web?.[ivy]?.hangAt ?? Infinity) <= (x.hostNow ?? 0) && x.ward?.encounter === 'idle', 60000, 200);
    check('hung: Ivy hangs in the web and his hand has gone', isHung(web) && web.ward?.extras?.web?.[ivy] != null, `web ${J(web.ward?.extras?.web)}, encounter ${web.ward?.encounter}`);
    // Hal calls from the station and walks straight out of its house.
    const sp = lh.ward.extras.station;
    // Hal calls from the station and walks straight out of its house, back to the parlour.
    const callAndReturn = async () => {
      let go = await wardGo(H, sp[0], sp[2], 90000, 0.45, sp[1]);
      for (let k = 0; k < 3 && !go.ok; k++) {
        await until(H.late, (x) => x.ward?.encounter === 'idle', 20000, 250);
        go = await wardGo(H, sp[0], sp[2], 90000, 0.45, sp[1]);
      }
      const s1 = await until(H.state, (x) => x.me?.canCall === true, 6000, 100);
      // FALL5: a careful caller presses only once the Rigger is idle again (not still busy at, or near, this house).
      await until(H.late, (x) => x.ward?.encounter === 'idle' || !x.ward, 30000, 250);
      const outH = await routeOut(H, door[0] - 0.3, door[2] + 2.2);
      await H.cmd('call');
      let back = await leaveBy(H, outH, door[0] - 0.3, door[2] + 2.2);
      for (let k = 0; k < 4 && !back.ok; k++) {
        const lw = await H.late();
        log(`  hung: Hal has no way back yet (${back.why}): encounter ${lw.ward?.encounter} house ${lw.ward?.house}, caught ${J(lw.ward?.caught)}, at ${J([lw.localBody?.x, lw.localBody?.z].map(r2))}`);
        if (!lw.ward || (lw.ward.caught ?? []).includes(hal)) break;
        await until(H.late, (x) => x.ward?.encounter === 'idle' || !x.ward, 20000, 250);
        back = await wardGo(H, door[0] - 0.3, door[2] + 2.2, 60000);
      }
      return { s1, back };
    };
    const first = await callAndReturn();
    let called = evOf(await H.late(), 'called').at(-1);
    check('hung: Hal calls the car at the station and gets back to the parlour', first.s1.me?.canCall === true && called && first.back.ok, `canCall ${first.s1.me?.canCall}, called ${J(called)}, back ${J({ ok: first.back.ok, why: first.back.why })}`);
    // FIX41: the car waits its 30 s and goes. Held up in the station's house by the Rigger the press drew, Hal can be
    // back only after it has gone (timing on a loaded PC); then he does what any player does: calls it again.
    const missedOrBoarding = (x) => x.ward?.phase === 'boarding' || evOf(x, 'bell').some((e) => e.t > (called?.t ?? 0));
    // PLAY1: back with the car there but under 4 s of its wait left (by the host's clock), too little to walk in: he
    // lets it go and calls again, as for a car already gone.
    const tooLate = async (x) => {
      const a = evOf(x, 'carArrived').filter((e) => e.t >= (called?.t ?? 0)).at(0);
      if (x.ward?.phase !== 'boarding' || !a || a.t + 30 - (x.hostNow ?? 0) >= 4) return x;
      log(`  hung: Hal is back with ${r2(a.t + 30 - (x.hostNow ?? 0))} s of the car's wait left: he lets it go`);
      return until(H.late, (y) => y.ward?.phase !== 'boarding' && evOf(y, 'bell').some((e) => e.t > (called?.t ?? 0)), 15000, 200);
    };
    let boarding = await tooLate(await until(H.late, missedOrBoarding, 120000, 200));
    for (let k = 0; k < 3 && boarding.ward?.phase !== 'boarding' && evOf(boarding, 'bell').some((e) => e.t > (called?.t ?? 0)); k++) {
      const bell0 = evOf(boarding, 'bell').filter((e) => e.t > (called?.t ?? 0)).at(0);
      log(`  hung: Hal was back after the car had gone (bell ${J(bell0)}); he calls it again (call ${k + 2})`);
      const again = await callAndReturn();
      called = evOf(await H.late(), 'called').at(-1);
      log(`  hung: call ${k + 2}: canCall ${again.s1.me?.canCall}, called ${J(called)}, back ${J({ ok: again.back.ok, why: again.back.why })}`);
      boarding = await tooLate(await until(H.late, missedOrBoarding, 120000, 200));
    }
    const arrived = evOf(boarding, 'carArrived').filter((e) => e.t >= (called?.t ?? 0)).at(0);
    await intoCar(H, door[0] + 0.3, door[2] - 1.3, 30000);
        // On DOWN (the right half walking in), as board() stands: a step right until the screen says so.
        await H.cmd('move 0 1 0 0');
        await until(H.state, (x) => x.me?.side === 'down', 3000, 30);
        await H.cmd('stopmove');
    const gone = await until(H.late, (x) => evOf(x, 'bell').some((e) => e.t > (arrived?.t ?? 0)) || x.depth === 7, 45000, 100);
    const bell = evOf(gone, 'bell').filter((e) => e.t > (arrived?.t ?? 0))[0];
    const shut = evOf(gone, 'doorsClosed').filter((e) => e.t > (arrived?.t ?? 0)).at(-1);
    // T6C: with the doors taking time the bell rings as they start to close ("doorsClosing"); its count comes at the shut.
    const rang = evOf(gone, 'doorsClosing').filter((e) => e.t > (arrived?.t ?? 0))[0] ?? bell;
    check('hung (PY1): Ivy still hangs when the car leaves: the bell 30 s after the car came, with Hal alone aboard',
      bell && rang && arrived && Math.abs(rang.t - arrived.t - 30) < 1.0 && bell.outcome === 'ride' && shut && J(shut.aboard ?? []) === J([hal]),
      `arrived ${J(arrived)}, rang ${J(rang)}, bell ${J(bell)}, doors ${J(shut)}`);
    const down = await until(H.late, (x) => x.depth === 7, 75000, 150);
    const is = await until(I.state, (x) => x.depth === 7, 60000, 150);
    check('hung (PY1): on floor 7 Hal rides on and Ivy is left behind as anyone not aboard (her own screen)',
      down.depth === 7 && is.depth === 7 && is.me?.status === 'leftBehind', `Hal at depth ${down.depth}; Ivy at depth ${is.depth}, status ${is.me?.status}`);
  } catch (e) {
    check('hung: the scenario ran to the end', false, String(e?.stack ?? e));
  } finally {
    const errors = [...(H?.g.lines ?? []), ...(I?.g.lines ?? []), ...srv.lines].filter((x) => /SCRIPT ERROR|ERROR: .*\.gd/.test(x));
    check('hung: no script errors', errors.length === 0, errors.slice(0, 4).join(' | '));
    for (const c of [H, I]) if (c) await c.close();
    srv.p.kill();
  }
}

log(`seed ${seed}, lift ${liftMinutes} min, ${quick ? 'quick' : 'full'}, no floor packs (everything ships in the game)`);
const jobs = [];
// PY1: the hung scenario runs after the main session, never beside it (both are timing-sensitive).
if (doMain) jobs.push(doHung ? mainSession().then(() => hungScenario()) : mainSession());
else if (doHung) jobs.push(hungScenario());
if (doFallback) { jobs.push(fallbackA()); if (!quick) jobs.push(fallbackB()); else skip('fallback B (reactor_place=0)', '--quick=1 runs the main session and fallback A only'); }
await Promise.allSettled(jobs);
await sleep(500);
cleanup();
if (findings.length) {
  console.log(`What the game did to the crew (reported, not failures): ${findings.length}`);
  for (const f of findings) console.log(`  FINDING ${f.what} (${f.detail})`);
}
const failed = results.filter((r) => !r.ok).length;
console.log(`${results.length - failed} passed, ${failed} failed`);
process.exit(failed ? 1 : 0);
