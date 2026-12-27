// T11a: a whole run with bots, headless, as a regression check (the owner, 5 Dec: "A whole run with bots, headless,
// as a regression check" ... "5-15 yes get to work"). One headless game plays alone with three crew bots
// (net/local_crew_bot.gd: companions that send ordinary inputs through real clients, with no host commands), and
// this script drives its one human over the game's test channel, as the other play_*.mjs do. The run is the game's
// own: the full deck from the Clinic down to the Reactor (the Annex on floor 3, the Hanging Ward on 6, the Reactor on
// 7), riding the lift between floors, the ride home banking the day, the prison, bed, and the next morning.
// What it sets, and why (none of it is a rule change; each is a test argument or a live setting the host's panel has):
//   - `quota=0` (auto=1 only, net/host_rules.gd quota_off_by_arg, as every play_*.mjs): no floor quota, so the human
//     calls the car once a reading has closed instead of after eight minutes of the bots' readings (the day quota stays);
//   - the panel: no false stop, the car boards for 60 s (the Ward's caller walks back from a far house), the Ward's
//     lift on its clock returns in a minute, the Reactor's lights hold 15 s (lift.false_stop, lift.board,
//     ward.lift_minutes, reactor.power_hold);
//   - the local room's clock at --timescale (default 1; the test channel's `timescale`).
// The human plays as a careful player does: on floors of rooms it keeps the landing, watching the resident, and waits
// for the car in a hide (tools/careful.mjs; on the Playroom the hide nearest the landing, out once the Minder is clear);
// on the Ward it walks the Ward's own routes to the call button and back (tools/play_late.mjs's way); on the Reactor it
// takes the fuse at the cut, restores the power, takes the tape, calls and goes to ground in the cable crawl.
// On each floor it checks:
//   1. the floor loaded for every player alike: the host's run seed, depth and plan digest, and each screen's (the
//      human's and each bot's own client, main.gd `crewfloor`) the same, the place the deck puts there, and on the
//      Ward and the Reactor every screen's own seed for it;
//   2. the floor's resident is there (the host's resident row, the Rigger drawn, the Reactor's four) and kept its rule
//      in what the log shows: every catch followed by the rules' own down, out or web (catches are FINDINGs);
//   3. a reading closed where the bots read the resident (the Clinic, the Annex); on the Playroom when one closed, else
//      SKIP (the Minder is read only while it counts, and the bots, who do not hide, are found first); on the Reactor
//      its tape taken off its table; elsewhere SKIP (the Groundskeeper pays only on his lean, the Rigger only up close,
//      which no bot plays);
//   4. the car left with everyone aboard on their feet, and whoever it left is out of the run (or, home, was put down
//      or out on that floor by the rules);
//   5. it reached floor 7 and came home; at the prison the day banked what the run's banked events say (the ledger),
//      the shares add up and each wallet holds its share; bed, and the next morning with every player on their feet;
//   6. no "SCRIPT ERROR" or "ERROR" line in the game's output (the engine's own shutdown warnings excepted);
//   7. the whole run inside --budget minutes of wall clock.
// What the game does to the crew (catches, downs, a day missed) is printed as FINDING, never a failure.
// Prints `N passed, M failed` last; exit code 1 on any failure. Headless only: no window opens.
//   node godot/tools/play_run.mjs [--port=5110] [--seed=run-1] [--quick=1] [--timescale=1] [--budget=45]
//        [--save-logs=DIR] [--floor=N (debugging: start on floor N, 1 to 5)]
//   --quick=1: the Clinic and the Annex (with one Clinic floor per descent the ride from floor 1 passes floor 2; with
//   CLINIC_ONCE=0 the game is started with clinic_once=0 and floor 2 is played), then BANK, the prison, bed and the next
//   morning. Every floor checks that the car's next stop is the one the descent should stop at.
// Ports 5110-5119 only (the test channel on --port). Stops every process it starts, also on failure.
import { spawn } from 'node:child_process';
import { existsSync, mkdirSync, mkdtempSync, rmSync, writeFileSync } from 'node:fs';
import { connect } from 'node:net';
import { tmpdir } from 'node:os';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { getIn, getOut, hideForTheWait, hidesOf } from './careful.mjs';

const here = dirname(fileURLToPath(import.meta.url));
const project = resolve(here, '..');
const root = resolve(project, '..');
const arg = (k, d) => (process.argv.find((a) => a.startsWith(`--${k}=`)) ?? `--${k}=${d}`).split('=')[1];
const port = Number(arg('port', 5110));
const seed = arg('seed', 'run-1');
const quick = arg('quick', '0') === '1';
// Debugging only: start the run on floor N of the deck (`floor=N` with auto=1, net/host_rules.gd start_depth_by_arg).
const first = Math.min(5, Math.max(1, Number(arg('floor', 1))));
const scale = Number(arg('timescale', 1));
const budgetMin = Number(arg('budget', quick ? 20 : 45));
const saveLogs = arg('save-logs', '');
const godot = process.env.GODOT || join(root, 'tools', 'godot', 'Godot_v4.7.2-stable_win64_console.exe');
if (!existsSync(godot)) throw new Error(`no engine at ${godot}: set GODOT`);
if (!(port >= 5110 && port <= 5119)) throw new Error(`port ${port} is outside 5110-5119`);
const LAST = quick ? 3 : 7;
// OC1, one Clinic floor per descent (sim/run.gd "OC1"; sim/places.gd next_depth): the ride from a cycle's Clinic (1, 8)
// stops two floors down, on the Annex.
const CLINIC_ONCE = process.env.CLINIC_ONCE !== '0';
const nextStop = (d) => (CLINIC_ONCE && d % 7 === 1 ? d + 2 : d + 1);
const BOARD_S = 60;
// Out of a hide for the car with at least this much of the boarding left (s).
const BELL_SPARE = 18;
// The places whose resident the bots read (net/local_crew_bot.gd: the nearest resident, recorded from within range).
const READ_BY_BOTS = ['clinic', 'annex'];
// The live settings the host sets on its panel before the first call (see the header).
const SETTINGS = [['lift.false_stop', 0], ['lift.board', 60], ['ward.lift_minutes', 1], ['reactor.power_hold', 15]];
const J = (x) => JSON.stringify(x);
const r2 = (x) => (Number.isFinite(x) ? Math.round(x * 100) / 100 : x);
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const t0 = Date.now();
const wall = () => ((Date.now() - t0) / 1000).toFixed(1);

let passed = 0;
let failed = 0;
const findings = [];
function log(s) { console.log(`[${wall()} s] ${s}`); }
function check(name, ok, detail = '') {
  if (ok) passed++; else failed++;
  console.log(`${ok ? 'PASS' : 'FAIL'}  ${name}${detail ? `  (${detail})` : ''}`);
  return ok;
}
let skipped = 0;
function skip(name, why) { skipped++; console.log(`SKIP  ${name}  (${why})`); }
function finding(what, detail) { findings.push({ what, detail }); log(`FINDING ${what} (${detail})`); }

// ---- the game process and its test channel
const userDir = mkdtempSync(join(tmpdir(), 'gd-run-'));
const procs = new Set();
const out = [];
function stopAll() { for (const p of procs) { try { p.kill(); } catch { /* gone */ } } }
process.on('exit', () => { stopAll(); try { rmSync(userDir, { recursive: true, force: true }); } catch { /* busy */ } });
process.on('SIGINT', () => { stopAll(); process.exit(1); });

function launch() {
  // BC1: assignments=0: this script calls the lift on a Clinic floor and does not do its required job (tools/play_desktop.mjs
  // --quota=20 does it).
  const args = ['--headless', '--path', 'godot', '--', 'auto=1', `testport=${port}`, `seed=${seed}`, 'bots=3', 'quota=0', 'assignments=0', 'name=ANA', ...(first > 1 ? [`floor=${first}`] : []), ...(CLINIC_ONCE ? [] : ['clinic_once=0'])];
  const p = spawn(godot, args, { cwd: root, env: { ...process.env, APPDATA: userDir, XDG_DATA_HOME: userDir }, stdio: ['ignore', 'pipe', 'pipe'] });
  procs.add(p);
  const keep = (b) => { for (const l of String(b).split(/\r?\n/)) if (l.trim()) out.push(l); };
  p.stdout.on('data', keep);
  p.stderr.on('data', keep);
  p.on('exit', () => procs.delete(p));
  return p;
}

let sock = null;
const waiting = [];
async function openLine() {
  for (let i = 0; i < 300 && !sock; i++) {
    sock = await new Promise((r) => { const s = connect(port, '127.0.0.1', () => r(s)); s.on('error', () => r(null)); });
    if (!sock) await sleep(150);
  }
  if (!sock) throw new Error('no test channel');
  let buf = '';
  sock.on('data', (d) => { buf += d; let i; while ((i = buf.indexOf('\n')) >= 0) { const l = buf.slice(0, i); buf = buf.slice(i + 1); waiting.shift()?.(l); } });
  sock.on('error', () => {});
}
const cmd = (c) => Promise.race([new Promise((r) => { waiting.push(r); sock.write(c + '\n'); }), sleep(30000).then(() => 'timeout')]);
const json = async (c) => { const t = await cmd(c); try { return JSON.parse(t); } catch { return { error: t }; } };
const state = () => json('state');
async function until(read, pred, ms = 30000, every = 120, what = 'a state') {
  const end = Date.now() + ms;
  let s = await read();
  while (!pred(s) && Date.now() < end) { await sleep(every); s = await read(); }
  if (!pred(s)) log(`TIMEOUT waiting for ${what} (${ms} ms)`);
  return s;
}

// ---- the expected deck (sim/places.gd FIXED and the North Star A2: the Clinic, the Annex on 3, the Playroom, the
// Arboretum fifth, the Hanging Ward sixth, the Reactor seventh; floor 2 the Clinic again, passed with one Clinic per descent)
const EXPECT = { 1: 'clinic', 2: 'clinic', 3: 'annex', 4: 'playroom', 5: 'arboretum', 6: 'ward', 7: 'reactor' };

// ---- what every floor checks
const banked = [];
let eventsSeen = 0;
const allEvents = [];
/** The run's events as the human's screen has them (`late` lists the lift, catch, reading and bank ones). */
async function newEvents() {
  const l = await json('late');
  const evs = l.events ?? [];
  const fresh = evs.slice(eventsSeen);
  eventsSeen = evs.length;
  allEvents.push(...fresh);
  return fresh;
}

async function floorAlike(depth) {
  const cf = await until(() => json('crewfloor'), (c) => c.host?.depth === depth && Object.values(c.screens ?? {}).length === 4 &&
    Object.values(c.screens).every((x) => x.depth === depth), 20000, 200, `every screen on floor ${depth}`);
  const h = cf.host ?? {};
  const screens = Object.entries(cf.screens ?? {});
  const same = screens.length === 4 && screens.every(([, x]) => x.seed === h.seed && x.depth === h.depth && x.plan === h.plan && x.place === h.place);
  check(`floor ${depth}: every player has the host's floor (seed, depth, plan digest)`, same,
    `host ${h.seed}/${h.depth} ${h.place} ${h.plan}; ${screens.map(([id, x]) => `${id} ${x.seed}/${x.depth} ${x.place} ${x.plan}`).join('; ')}`);
  // The Ward and the Reactor are drawn over the floor's plan from their own blocks: their place is the block's.
  const l = EXPECT[depth] === 'ward' || EXPECT[depth] === 'reactor' ? await until(H.late, (x) => (EXPECT[depth] === 'ward' ? x.ward : x.reactor) != null, 30000, 200, `the ${EXPECT[depth]} block`) : null;
  const place = EXPECT[depth] === 'ward' ? (l.ward ? 'ward' : h.place) : EXPECT[depth] === 'reactor' ? (l.reactor ? 'reactor' : h.place) : h.place;
  check(`floor ${depth}: the deck's place (${EXPECT[depth]})`, place === EXPECT[depth], `host plan ${h.place}${l ? `, ward block ${l.ward != null}, reactor block ${l.reactor != null}` : ''}`);
  // The floor's resident is there: the host's resident row on a floor of rooms, the Rigger as the screen draws him on
  // the Ward, the four bodies on the Reactor.
  const st = await state();
  const resident = EXPECT[depth] === 'ward' ? st.rigger != null : EXPECT[depth] === 'reactor' ? (l?.reactor?.crew ?? []).length === 4
    : st.orderly != null && Number.isFinite(st.orderly.x);
  check(`floor ${depth}: the floor's resident is there`, resident, EXPECT[depth] === 'ward' ? `rigger ${J(st.rigger)?.slice(0, 120)}` :
    EXPECT[depth] === 'reactor' ? `${(l?.reactor?.crew ?? []).length} bodies` : `resident at ${J([r2(st.orderly?.x), r2(st.orderly?.z)])} (${st.orderly?.mode})`);
  if (l) {
    const key = EXPECT[depth] === 'ward' ? 'ward' : 'reactor';
    const seeds = screens.map(([id, x]) => [id, x[key]]);
    check(`floor ${depth}: every screen has the same ${key} seed`, seeds.every(([, v]) => v != null && v === seeds[0][1]), J(seeds));
  }
  return cf;
}

// ---- moving the human
async function plan() { return json('plan'); }
async function stepOut() {
  const p = (await plan()).car;
  await cmd(`face ${p.doorX - p.inX * 3} ${p.doorZ - p.inZ * 3}`);
  await cmd('move 1 0 0 0');
  await sleep(1800);
  await cmd('stopmove');
}
async function toLanding() {
  const pl = await plan();
  const r = await cmd(`walkto ${pl.landing.level} ${pl.landing.x} ${pl.landing.y} 3`);
  let k = 0;
  const s = await until(async () => {
    const x = await state();
    if (++k % 8 === 0) log(`  walking to the landing (${r}): me ${J([r2(x.me?.x), r2(x.me?.z), x.me?.level, x.me?.status, x.me?.gait])} auto ${x.auto} hide ${x.mySeek?.phase}/${x.mySeek?.status} resident ${J([r2(x.orderly?.x), r2(x.orderly?.z), x.orderly?.mode])} prompt "${x.client?.prompt}"`);
    return x;
  }, (x) => x.auto !== 'walking', 30000, 120, 'the walk to the landing');
  if (s.auto === 'walking') await cmd('stopwalk');
  return pl;
}
async function board(side = 'down') {
  const pl = await toLanding();
  const p = pl.car;
  await cmd(`face ${p.doorX + p.inX * 2} ${p.doorZ + p.inZ * 2}`);
  await cmd('move 1 0 0 0');
  await until(state, (s) => s.me?.aboard === true && Math.abs((s.me.x - p.doorX) * p.inX + (s.me.z - p.doorZ) * p.inZ) > 1.1, 8000, 40, 'aboard');
  await cmd(side === 'bank' ? 'move 0 -1 0 0' : 'move 0 1 0 0');
  const s = await until(state, (x) => x.me?.side === side, 4000, 40, `the ${side} side`);
  await cmd('stopmove');
  return s;
}

// ---- a floor of rooms (the Clinic, the Annex, the Playroom, the Arboretum)
/** Out of the car to the landing; the bots read the resident while the human keeps the landing, facing the resident
 * when it is near (a crew's watch); once a reading has closed on this floor, the call, and in on `side`. */
async function roomsFloor(depth, side) {
  // The host's clock starts again on each floor: this floor's events are those after its arrival.
  const base = ((await H.late()).events ?? []).length;
  await stepOut();
  await toLanding();
  const end = Date.now() + 240000;
  let s = await state();
  let read = [];
  while (Date.now() < end) {
    s = await state();
    if (s.me?.status !== 'ok' || s.depth !== depth) break;
    read = ((await H.late()).events ?? []).slice(base).filter((e) => e.type === 'readingClosed');
    if (read.length && s.me?.canCall) break;
    if (!(s.others ?? []).some((o) => o.status === 'ok') || (!READ_BY_BOTS.includes(EXPECT[depth]) && EXPECT[depth] !== 'playroom' && Date.now() > end - 210000)) break;
    if (EXPECT[depth] === 'playroom' && s.seek?.counting) {
      // A count (a bot's noise filled the Minder's anger): hide, as everyone must, until it is over and the Minder is
      // clear, then back to the landing.
      await hideNearest(depth, 'a count');
      continue;
    }
    const o = s.orderly;
    if (o && !s.dark && o.level === s.me.level && o.distance < 20) await cmd(`face ${o.x} ${o.z} ${(o.pose?.y ?? o.level * 3.2) + 1.4}`);
    await sleep(300);
  }
  if (s.me?.status === 'ok' && s.depth === depth) await toLanding();
  if (s.me?.status !== 'ok' || s.depth !== depth) return s;
  await cmd('call');
  s = await until(state, (x) => ['coming', 'boarding'].includes(x.phase) || x.me?.status !== 'ok', 15000, 100, 'the call');
  log(`floor ${depth}: called (${s.phase})`);
  // The wait for the car as a careful player plays it (tools/careful.mjs): into a hide it cannot see us get into.
  const ctx = { cmd, state, wait: sleep, until: (pred, ms, every) => until(state, pred, ms, every, 'a careful state') };
  let hid = null;
  if (s.phase === 'coming' && s.me?.status === 'ok' && EXPECT[depth] === 'playroom') {
    // The Playroom: the call starts its last count (the Minder seeks the floor). The hide nearest the landing, so the
    // walk back to the car after the count is short (the car boards for 30 s).
    const pl = await plan();
    const lx = pl.landing.x * 2 + 1;
    const lz = pl.landing.y * 2 + 1;
    const hides = (await hidesOf(ctx)).filter((h) => h.level === s.me.level && h.kind !== 'desk')
      .sort((a, b) => Math.hypot(a.front[0] - lx, a.front[1] - lz) - Math.hypot(b.front[0] - lx, b.front[1] - lz));
    if (hides[0]) hid = { s: await getIn(ctx, hides[0]), note: `the hide nearest the landing, ${r2(Math.hypot(hides[0].front[0] - lx, hides[0].front[1] - lz))} m from it` };
    log(`floor ${depth}: the last count: ${hid?.note ?? 'no hide'} (${hid?.s?.mySeek?.phase})`);
  } else if (s.phase === 'coming' && s.me?.status === 'ok') {
    hid = await hideForTheWait(ctx);
    log(`floor ${depth}: waiting for the car in a hide (${hid.note}; ${hid.s?.mySeek?.phase})`);
  }
  let seen = '';
  s = await until(async () => {
    const x = await state();
    const line = `${x.phase} me ${x.me?.status} hide ${x.mySeek?.phase}${x.seek?.counting ? ' (counting)' : ''}`;
    if (line !== seen) { seen = line; log(`floor ${depth}: ${line}`); }
    return x;
  }, (x) => (x.phase === 'boarding' && (x.client?.doors ?? 0) > 0.9) || x.me?.status !== 'ok', 180000, 300, 'the car back');
  if (s.mySeek?.phase === 'inside') {
    // Out only once the resident is clear of the hide and the landing (the Minder grabs within a metre, also while the
    // car boards; the Temp chases a lone player it sees), or with only BELL_SPARE s of the boarding left.
    const pl = await plan();
    const lx = pl.landing.x * 2 + 1;
    const lz = pl.landing.y * 2 + 1;
    const clear = (x) => !x.orderly || x.orderly.level !== x.me?.level ||
      (Math.hypot(x.orderly.x - x.me.x, x.orderly.z - x.me.z) > 9 && Math.hypot(x.orderly.x - lx, x.orderly.z - lz) > 9);
    s = await until(state, (x) => clear(x) || x.phase !== 'boarding' || (x.bellLeft ?? 99) < BELL_SPARE, 60000, 150, 'the resident clear of the way');
    log(`floor ${depth}: out of the hide with the resident ${r2(Math.hypot(s.orderly?.x - s.me?.x, s.orderly?.z - s.me?.z))} m away (${s.orderly?.mode}), bell in ${r2(s.bellLeft)} s`);
  }
  if (s.mySeek?.phase === 'inside') s = await getOut(ctx);
  log(`floor ${depth}: at the car: me ${J({ st: s.me?.status, x: r2(s.me?.x), z: r2(s.me?.z), hide: s.mySeek?.phase })}`);
  if (s.me?.status !== 'ok') return s;
  s = await board(side);
  log(`floor ${depth}: aboard on ${s.me?.side}, bots ${J((s.others ?? []).map((o) => [o.id, o.status, o.aboard]))}`);
  return until(state, (x) => x.phase === 'riding' || x.depth !== depth, 90000, 150, 'the doors shut');
}


/** The Playroom: into the hide nearest the human until the count is over and the Minder is clear, then back to the
 * landing. */
async function hideNearest(depth, why) {
  const ctx = { cmd, state, wait: sleep, until: (pred, ms, every) => until(state, pred, ms, every, 'a careful state') };
  let s = await state();
  const hides = (await hidesOf(ctx)).filter((h) => h.level === s.me.level && h.kind !== 'desk')
    .sort((a, b) => Math.hypot(a.front[0] - s.me.x, a.front[1] - s.me.z) - Math.hypot(b.front[0] - s.me.x, b.front[1] - s.me.z));
  if (!hides[0]) return;
  s = await getIn(ctx, hides[0]);
  log(`floor ${depth}: ${why}: into the hide ${r2(Math.hypot(hides[0].front[0] - s.me?.x, hides[0].front[1] - s.me?.z))} m off (${s.mySeek?.phase})`);
  const clear = (x) => !x.orderly || Math.hypot(x.orderly.x - x.me.x, x.orderly.z - x.me.z) > 9;
  // Over: not counting, past the calm after the search (seek.calmUntil, host time), and the Minder clear of the hide.
  s = await until(state, (x) => (!x.seek?.counting && (x.hostNow ?? 0) >= (x.seek?.calmUntil ?? 0) && clear(x)) || x.me?.status !== 'ok', 150000, 300, 'the count over');
  if (s.mySeek?.phase === 'inside') await getOut(ctx);
  if ((await state()).me?.status === 'ok') await toLanding();
}

// ---- the Hanging Ward and the Reactor: the human walks them as tools/play_late.mjs's crew does (its helpers, for one
// player: the Ward's own routes, `wardroute`; the station's plan cells, `walkto`). The bots play as they do anywhere.
const H = { label: 'Ana', cmd, state: () => state(), late: () => json('late'), medic: false };
const flat = (a, b) => Math.hypot(a[0] - b[0], a[2] - b[2]);
const evOf = (l, ty) => (l.events ?? []).filter((e) => e.type === ty);
const PACE = 0.5;
const STEP_MS = 400;
const EDGE_BEHIND = 1;
const EDGE_AHEAD = 4;
const QUIET_REACH = 11;
let quietAt = null;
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
    const edge = route.slice(Math.max(0, i - EDGE_BEHIND), i + EDGE_AHEAD + 1).some((q) => q[3] === 1);
    const quiet = quietAt != null && Math.hypot(at[0] - quietAt.x, at[2] - quietAt.z) < QUIET_REACH;
    await c.cmd(edge || quiet ? 'move 1 0 0 1' : `move ${PACE} 0 0 0`);
    if (last && flat(at, last) > 0.05) stuckSince = Date.now();
    if (Date.now() - stuckSince > 2500) { ended = `held still at step ${i} of ${route.length} (status ${s.me.status})`; break; }
    last = at;
    await sleep(45);
  }
  await c.cmd('stopmove');
  await sleep(150);
  const s = await c.state();
  return { at: [s.me?.x, s.me?.y, s.me?.z], reached: route.length ? flat([s.me?.x, s.me?.y, s.me?.z], route[route.length - 1]) : NaN, ended };
}
async function wardGo(c, x, z, ms = 60000, radius = 0.45, y = null) {
  const yArg = y == null ? '' : ` ${y}`;
  let res = null;
  for (let tries = 0; tries < 3; tries++) {
    let route = JSON.parse(await c.cmd(`wardroute ${x} ${z} ${radius}${yArg}`));
    if (!route.length) { await sleep(1000); route = JSON.parse(await c.cmd(`wardroute ${x} ${z} ${radius}${yArg}`)); }
    if (!route.length) return { ok: false, why: 'no route', reached: NaN };
    res = await follow(c, route, ms);
    if (Math.hypot(res.at[0] - x, res.at[2] - z) < radius + 0.4) return { ok: true, ...res, steps: route.length };
  }
  return { ok: false, why: `stopped short (${res?.ended})`, ...res };
}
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
  if (!stays || leg.length >= join) return r;
  return [...leg, ...r.slice(join + 1)];
}
async function routeOut(c, x, z) {
  const r = JSON.parse(await c.cmd(`wardroute ${x} ${z} 0.45`));
  return r.length ? noDetour(c, r) : null;
}
function leaveBy(c, route, x, z, ms = 60000) {
  if (!route) return wardGo(c, x, z, ms);
  return follow(c, route, ms).then((res) => ({ ok: Math.hypot(res.at[0] - x, res.at[2] - z) < 0.85, ...res, steps: route.length }));
}
async function intoCar(c, x, z, ms = 30000) {
  await c.cmd(`face ${x} ${z}`);
  await c.cmd('move 1 0 0 0');
  const s = await until(c.state, (q) => q.me?.aboard === true && Math.hypot(q.me.x - x, q.me.z - z) < 0.5, 5000, 30, 'into the car');
  await c.cmd('stopmove');
  if (s.me?.aboard === true) return { ok: true };
  return wardGo(c, x, z, ms);
}
const cellOf = (x, z) => [Math.floor(x / 2), Math.floor(z / 2)];
const cellMid = (c) => [c[0] * 2 + 1, c[1] * 2 + 1];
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
async function press(c, held = 400) { await c.cmd('use 1'); await sleep(held); await c.cmd('use 0'); }
const runners = (l) => (l.reactor?.crew ?? []).filter((b) => b[5] === 'zombie_run');
const nearRun = (l, x, z) => Math.min(Infinity, ...runners(l).map((b) => Math.hypot(b[0] - x, b[2] - z)));
async function drive(c, x, z, near, { creep = false, sprint = false, chased = 9, ms = 30000 } = {}) {
  const end = Date.now() + ms;
  const [cx, cz] = cellOf(x, z);
  let gait = '';
  let s = await c.state();
  let idle = 0;
  while (s.me && s.me.status === 'ok' && Math.hypot(s.me.x - x, s.me.z - z) > Math.max(near, 1.6) && Date.now() < end) {
    const l = await c.late();
    const want = creep ? 'creep' : sprint || nearRun(l, s.me.x, s.me.z) < chased ? 'sprint' : 'walk';
    if (want !== gait || (s.auto !== 'walking' && idle % 3 === 0)) { await c.cmd(`walkto 0 ${cx} ${cz} ${want === 'sprint' ? 5 : want === 'creep' ? 1.2 : 3} ${want}`); gait = want; }
    await sleep(110);
    s = await c.state();
    if (s.auto === 'walking') idle = 0;
    else if (gait === want && ++idle >= 6) break;
  }
  await c.cmd('stopwalk');
  if (s.me?.status !== 'ok') return s;
  return approach(c, x, z, near, creep ? 'creep' : sprint ? '1' : '0', 6000);
}
let crawlCells = new Set();
const inCrawl = (x, z) => crawlCells.has(cellOf(x, z).join(','));
async function intoCrawlBy(c, mouth, deep, opts = {}) {
  const o = cellMid(mouth.out);
  const i = cellMid(mouth.in);
  const d = cellMid(deep);
  let s = await drive(c, o[0], o[1], 0.6, opts);
  if (s.me?.status === 'ok') s = await approach(c, i[0], i[1], 0.45, 'creep', 8000);
  if (s.me?.status === 'ok') s = await approach(c, d[0], d[1], 0.5, 'creep', 8000);
  return { s, inCrawl: s.me ? inCrawl(s.me.x, s.me.z) : false };
}
async function outOfCrawl(c, mouth) {
  const i = cellMid(mouth.in);
  const o = cellMid(mouth.out);
  let s = await approach(c, i[0], i[1], 0.45, 'creep', 12000);
  if (s.me?.status === 'ok') s = await approach(c, o[0], o[1], 0.5, 'creep', 6000);
  return s;
}


/** The Hanging Ward: out of the car (it leaves once nobody is in it), to the station's button, the call, straight out
 * and back to the parlour by the lift, and in on DOWN when the car comes. Returns the state once the car has gone. */
async function wardFloor(depth) {
  let l = await until(H.late, (x) => x.ward && x.wardModel, 30000, 200, 'the Ward block');
  check(`floor ${depth}: the Ward is drawn natively from the host's block`, l.ward?.native === true && l.wardDrawn === true, `native ${l.ward?.native}, drawn ${l.wardDrawn}`);
  const door = l.wardModel.liftDoor;
  // The host's clock starts again on each floor: the Ward's own events are those after its arrival.
  const base = (l.events ?? []).length;
  const evW = (x, ty) => (x.events ?? []).slice(base).filter((e) => e.type === ty);
  const called = l.ward?.extras?.called === true;
  const out = await wardGo(H, door[0] - 0.3, door[2] + 2.6, 30000);
  log(`floor ${depth}: out of the Ward's car ${J({ ok: out.ok, why: out.why })}; the lift is ${called ? 'called from house ' + l.ward.extras.stationHouse : 'on its clock'}`);
  l = await until(H.late, (x) => x.ward?.phase !== 'unloading' || !x.ward, 30000, 200, 'the Ward car leaving');
  const bots = (await state()).others ?? [];
  if (l.ward?.phase === 'unloading') {
    finding(`floor ${depth}: the Ward's car did not leave (it waits while anyone is in it)`, `bots ${J(bots.map((o) => [o.id, o.status, o.aboard]))}`);
  }
  const h = l.wardModel?.layoutHouses?.[l.ward?.extras?.stationHouse];
  quietAt = h && Number.isFinite(h.x) && Number.isFinite(h.y) ? { x: h.x, z: h.y } : null;
  let calledAt = null;
  for (let k = 0; k < 4 && called; k++) {
    l = await H.late();
    if (!l.ward) break;
    const st = l.ward.extras.station;
    await until(H.late, (x) => x.ward?.encounter === 'idle' || !x.ward, 60000, 250, 'the Rigger idle');
    let go = await wardGo(H, st[0], st[2], 90000, 0.45, st[1]);
    for (let j = 0; j < 3 && !go.ok; j++) {
      await until(H.late, (x) => x.ward?.encounter === 'idle' || !x.ward, 20000, 250, 'the Rigger idle');
      go = await wardGo(H, st[0], st[2], 90000, 0.45, st[1]);
    }
    let s1 = await until(state, (x) => x.me?.canCall === true || x.me?.status !== 'ok', 6000, 100, 'the button in reach');
    if (s1.me?.canCall !== true && s1.me?.status === 'ok') { await wardGo(H, st[0], st[2], 30000, 0.25, st[1]); s1 = await until(state, (x) => x.me?.canCall === true, 6000, 100, 'the button in reach'); }
    if (s1.me?.status !== 'ok') break;
    const way = await routeOut(H, door[0] - 0.3, door[2] + 2.2);
    const before = calledAt;
    await cmd('call');
    const leaving = leaveBy(H, way, door[0] - 0.3, door[2] + 2.2);
    const c1 = await until(H.late, (x) => evW(x, 'called').some((e) => before == null || e.t > before), 5000, 50, 'the call');
    calledAt = evW(c1, 'called').filter((e) => before == null || e.t > before).at(0)?.t ?? calledAt;
    log(`floor ${depth}: called the Ward's car at the station (house ${l.ward.extras.stationHouse}): canCall ${s1.me?.canCall}, call at ${calledAt}`);
    let back = await leaving;
    for (let j = 0; j < 4 && !back.ok; j++) {
      const lw = await H.late();
      if (!lw.ward || (lw.ward.caught ?? []).includes(lw.me)) break;
      await until(H.late, (x) => x.ward?.encounter === 'idle' || !x.ward, 20000, 250, 'the Rigger idle');
      back = await wardGo(H, door[0] - 0.3, door[2] + 2.2, 30000);
    }
    log(`floor ${depth}: back by the lift ${J({ ok: back.ok, why: back.why })}`);
    // The Ward block's phase reads "away" while the car is coming too (net/host.gd _ward_lift_phase): a car that came
    // and went without the human is its bell after the call.
    const rang = (x) => evW(x, 'bell').some((e) => e.t > (calledAt ?? 0));
    l = await until(H.late, (x) => x.ward?.phase === 'boarding' || rang(x) || !x.ward, 150000, 300, 'the Ward car back');
    if (!l.ward) break;
    if (l.ward.phase !== 'boarding') { log(`floor ${depth}: the car came and went while the human walked back (host ${l.hostNow}; ${J(evW(l, 'carArrived').concat(evW(l, 'bell')).map((e) => [e.type, e.t]))}); calling again`); continue; }
    const arrived = evW(l, 'carArrived').filter((e) => e.t >= (calledAt ?? 0)).at(0);
    const left = (arrived?.t ?? l.hostNow) + BOARD_S - l.hostNow;
    if (left < 6) { await until(H.late, (x) => x.ward?.phase !== 'boarding' || !x.ward, 20000, 200, 'the car gone'); continue; }
    break;
  }
  l = await H.late();
  if (l.ward?.phase === 'boarding' && !(l.ward.caught ?? []).includes(l.me)) {
    const ic = await intoCar(H, door[0] + 0.3, door[2] - 1.3, 30000);
    await cmd('move 0 1 0 0');
    await until(state, (x) => x.me?.side === 'down', 3000, 30, 'DOWN');
    await cmd('stopmove');
    log(`floor ${depth}: into the Ward's car ${J({ ok: ic.ok })}`);
  } else log(`floor ${depth}: not boarding (${l.ward?.phase}), caught ${J(l.ward?.caught)}`);
  quietAt = null;
  return until(state, (x) => x.depth !== depth || x.phase === 'riding', 120000, 200, 'the Ward car gone');
}

/** The Reactor: out, to the fuse, the cut, the fuse to the cabinet, the tape off its table, the call, to ground in the
 * cable crawl, and out to the car when it is in. What the four do is the game's (FINDING), never a failure. */
async function reactorFloor(depth) {
  let l = await until(H.late, (x) => x.depth === depth && x.reactor && x.station, 60000, 200, 'the Reactor block');
  check(`floor ${depth}: the Reactor is a native station from the host's block`, l.reactor?.native === true && l.place === 'reactor', `native ${l.reactor?.native}, place ${l.place}`);
  const st = l.station;
  const fuse = l.reactor.fuseAt;
  const tape = l.reactor.tapeAt;
  const cab = st.cabinet.at;
  crawlCells = new Set((st.crawl ?? []).map((c) => `${c[0]},${c[1]}`));
  const mouths = (st.crawl_mouths ?? []).map((m) => {
    const a = crawlCells.has(`${m[0]},${m[1]}`);
    return { out: a ? [m[2], m[3]] : [m[0], m[1]], in: a ? [m[0], m[1]] : [m[2], m[3]] };
  });
  const deeper = (m) => {
    for (const [dx, dz] of [[0, -1], [0, 1], [-1, 0], [1, 0]]) {
      const c = [m.in[0] + dx, m.in[1] + dz];
      if (crawlCells.has(`${c[0]},${c[1]}`) && (c[0] !== m.out[0] || c[1] !== m.out[1])) return c;
    }
    return m.in;
  };
  const hatch = mouths[0];
  await stepOut();
  let f = await drive(H, fuse[0], fuse[2], 1.2);
  log(`floor ${depth}: by the fuse (${r2(Math.hypot(f.me?.x - fuse[0], f.me?.z - fuse[2]))} m), waiting for the cut`);
  l = await until(H.late, (x) => evOf(x, 'powerCut').length > 0 || x.depth !== depth, 120000, 100, 'the power cut');
  for (let k = 0; k < 6 && (await H.late()).reactor?.holder !== l.me; k++) await press(H, 250);
  l = await H.late();
  if (l.reactor?.holder !== l.me) finding(`floor ${depth}: the human did not get the fuse`, `holder ${l.reactor?.holder}`);
  let at = await drive(H, cab[0], cab[2], 1.3, { sprint: true });
  for (let k = 0; k < 6 && at.me?.status === 'ok' && evOf(await H.late(), 'powerRestored').length === 0; k++) { await press(H, 250); at = await state(); }
  l = await until(H.late, (x) => evOf(x, 'powerRestored').length > 0, 3000, 50, 'the power back');
  const restored = evOf(l, 'powerRestored').length > 0;
  if (!restored) finding(`floor ${depth}: the power was not restored`, `human ${at.me?.status}, ${r2(Math.hypot(at.me?.x - cab[0], at.me?.z - cab[2]))} m from the cabinet`);
  // The tape off its table (the floor's findable), then the call.
  if ((await state()).me?.status === 'ok') {
    const tp = await drive(H, tape[0], tape[2], 1.4, { chased: 12 });
    for (let k = 0; k < 4 && tp.me?.status === 'ok' && (await H.late()).reactor?.cassetteHolder !== l.me; k++) await press(H, 300);
  }
  if (restored && (await state()).me?.status === 'ok') {
    const pl = await plan();
    const lx = pl.landing.x * 2 + 1;
    const lz = pl.landing.y * 2 + 1;
    await drive(H, lx, lz, 1.0, { chased: 12 });
    await cmd(`face ${pl.car.doorX} ${pl.car.doorZ} 2.0`);
    await until(state, (x) => x.me?.canCall === true || x.me?.status !== 'ok', 8000, 100, 'the call button');
    await cmd('call');
    const c = await until(state, (x) => ['coming', 'boarding'].includes(x.phase) || x.me?.status !== 'ok', 8000, 60, 'the call');
    log(`floor ${depth}: called with the power back (${c.phase})`);
    if (hatch && c.me?.status === 'ok') {
      const ic = await intoCrawlBy(H, hatch, deeper(hatch), { sprint: true });
      log(`floor ${depth}: to ground in the crawl ${ic.inCrawl}`);
    }
    const w = await until(state, (x) => x.phase === 'boarding' || x.me?.status !== 'ok' || x.depth !== depth, 150000, 250, 'the car');
    if (w.phase === 'boarding' && w.me?.status === 'ok') {
      if (hatch && inCrawl(w.me.x, w.me.z)) await outOfCrawl(H, hatch);
      await drive(H, lx, lz, 1.0, { chased: 12 });
      const b = await board('down');
      log(`floor ${depth}: aboard ${b.me?.aboard} on ${b.me?.side}`);
    }
  }
  return until(state, (x) => x.depth !== depth, 150000, 300, 'the ride up');
}

// ---- the checks on what the run's events show
/** The resident kept its rule in what the log shows: every catch of a player is followed by the rules' own down,
 * out, web or taken for that player, and nobody is caught twice without getting up in between. */
function residentRule(depth, evs) {
  const caught = evs.filter((e) => e.type === 'caught');
  const after = (e, types) => evs.some((x) => x.t >= e.t && types.includes(x.type) && (x.playerId ?? x.id) === e.playerId);
  const bad = caught.filter((e) => !after(e, ['downed', 'out', 'taken', 'ward_hung', 'ward_contact']) && e.fall !== true);
  if (caught.length) finding(`floor ${depth}: ${caught.length} catch(es)`, J(caught.map((e) => [e.playerId, r2(e.t), e.by ?? ''])));
  check(`floor ${depth}: every catch led to the rules' own down, out or web (the resident kept its rule)`, bad.length === 0, bad.length ? J(bad) : `${caught.length} catch(es)`);
}
/** The lift left with every player on their feet aboard, or those it left are out of the run, as the rules say. */
function leftBehind(depth, evs, s, arrivedOut = new Set()) {
  // The doors that shut as the car left this floor (the last ones; an empty car is the rules' too when nobody was left
  // on their feet).
  const shut = evs.filter((e) => e.type === 'doorsClosed').at(-1);
  if (!shut) { check(`floor ${depth}: the car left the floor`, false, 'no doorsClosed'); return; }
  const aboard = new Set(shut.aboard ?? []);
  const rows = [{ id: 'me', status: s.me?.status }, ...(s.others ?? []).map((o) => ({ id: o.id, status: o.status }))].filter((r) => !arrivedOut.has(r.id));
  // Not aboard: out of the run at the next stop, or (home, where everyone is back on their feet) put down, caught or
  // out on this floor by the rules.
  const fell = (id) => evs.some((e) => ['caught', 'downed', 'out', 'ward_hung'].includes(e.type) && (e.playerId ?? e.id) === id);
  const wrong = rows.filter((r) => (aboard.has(r.id) ? r.status !== 'ok' && r.status !== 'down' : r.status === 'ok' && !(s.depth === 0 && fell(r.id))));
  check(`floor ${depth}: the car left with ${J([...aboard])} aboard; whoever it left is out of the run`, wrong.length === 0,
    `${rows.map((r) => `${r.id} ${r.status}`).join(', ')}`);
}
/** The day's pay: what the run banked (the banked events' totals) is the day's banked, its shares add up to it (less
 * than one credit each lost to rounding), and each wallet holds its share (a fresh profile starts at 0). */
function ledger(result) {
  const totals = allEvents.filter((e) => e.type === 'banked').map((e) => Math.floor(Number(e.summary?.total ?? 0)));
  const sum = totals.reduce((a, b) => a + b, 0);
  const shares = Object.values(result?.shares ?? {}).reduce((a, b) => a + b, 0);
  const n = Object.keys(result?.shares ?? {}).length;
  check('the prison: the day banked what the run banked (the ledger)', result && (result.wiped ? result.banked === 0 : result.banked === sum),
    `banked events ${J(totals)}, day result banked ${result?.banked}, kind ${result?.kind}, wiped ${result?.wiped}`);
  check('the prison: the shares add up to the banked pay and each wallet holds its share', result && shares <= result.banked && result.banked - shares < Math.max(1, n) &&
    Object.entries(result.shares ?? {}).every(([id, v]) => (result.credits ?? {})[id] === v), `shares ${J(result?.shares)}, credits ${J(result?.credits)}`);
}

async function main() {
  log(`seed ${seed}, ${quick ? 'quick' : 'full'}, timescale ${scale}, budget ${budgetMin} min`);
  launch();
  await openLine();
  for (let i = 0; i < 200; i++) { if ((await cmd('ui alone')) === 'ok') break; await sleep(100); }
  for (let i = 0; i < 80; i++) { if ((await json('screen')).screen === 'face') break; await sleep(100); }
  await cmd('draw done');
  let s = await until(state, (x) => x.depth === first && x.phase === 'unloading' && (x.client?.doors ?? 0) > 0.9, 90000, 200, 'the first floor');
  check('the run starts on floor 1 with the human and three bots', s.depth === first && (s.others ?? []).length === 3, `depth ${s.depth}, others ${(s.others ?? []).length}`);
  for (const [k, v] of SETTINGS) {
    const r = await cmd(`panel set ${k} ${v}`);
    if (r !== 'sent') log(`panel set ${k} ${v}: ${r}`);
  }
  const ps = await json('panel state');
  log(`panel: asked ${J(ps.asked)}`);
  if (scale !== 1) log(`timescale: ${await cmd(`timescale ${scale}`)}`);
  const day0 = s.day?.index ?? 1;
  let reached = 0;
  let since = -1;
  for (let depth = first; depth <= LAST; depth = nextStop(depth)) {
    const cf = await floorAlike(depth);
    log(`floor ${depth}: ${cf.host?.place}, every screen ${Object.keys(cf.screens ?? {}).join(', ')}`);
    const place = EXPECT[depth];
    // Who was already out of the run as the car came to this floor (left behind, out for the day): not on it.
    const at0 = await state();
    const arrivedOut = new Set([{ id: 'me', status: at0.me?.status }, ...(at0.others ?? [])].filter((o) => o.status === 'out' || o.status === 'leftBehind').map((o) => o.id));
    const side = depth === LAST && place !== 'reactor' ? 'bank' : 'down';
    if (place === 'ward') s = await wardFloor(depth);
    else if (place === 'reactor') s = await reactorFloor(depth);
    else s = await roomsFloor(depth, side);
    s = await until(state, (x) => x.depth !== depth && x.phase !== 'riding' && x.phase != null, 150000, 200, 'the next stop');
    const l = await H.late();
    since = l.hostNow ?? since;
    const evs = await newEvents();
    log(`floor ${depth}: ${J(evs.filter((e) => e.type !== 'ward_weight').map((e) => [e.type, e.playerId ?? e.id ?? '', r2(e.t)]))}`);
    log(`floor ${depth} done: now depth ${s.depth} place ${s.place} phase ${s.phase}, me ${s.me?.status}, bots ${J((s.others ?? []).map((o) => [o.id, o.status]))}`);
    // A reading on the floor, before the call or during the Playroom's last count (its Minder is read while it counts).
    const read = evs.filter((e) => e.type === 'readingClosed');
    if (place === 'reactor') {
      const tape = evs.filter((e) => e.type === 'tapeTaken');
      check(`floor ${depth}: the Reactor's findable, its tape, was taken off its table`, tape.length > 0, J(tape.map((e) => [e.playerId, r2(e.t)])));
    } else if (READ_BY_BOTS.includes(place)) {
      check(`floor ${depth}: a reading was taken on the floor`, read.length > 0, `${read.length} closed: ${J(read.slice(0, 4).map((e) => [e.playerId, r2(e.value)]))}`);
    } else if (place === 'playroom' && read.length) {
      check(`floor ${depth}: a reading was taken on the floor`, true, `${read.length} closed: ${J(read.slice(0, 4).map((e) => [e.playerId, r2(e.value)]))}`);
    } else if (place === 'playroom') {
      skip(`floor ${depth}: a reading on the floor`, 'the Minder is read only while it counts, and the bots, who do not hide, were found before a reading closed');
    } else skip(`floor ${depth}: a reading on the floor`, `no bot reads the ${place}'s resident (it pays only up close, in its own way); ${read.length} closed`);
    residentRule(depth, evs);
    leftBehind(depth, evs, s, arrivedOut);
    reached = depth;
    if (s.depth === 0 || s.place === 'prison') break;
    check(`floor ${depth}: the car's next stop is floor ${nextStop(depth)}`, s.depth === nextStop(depth), `depth ${s.depth} (${s.place})`);
  }
  check(`the descent reached floor ${LAST} (${EXPECT[LAST]}) and came home`, reached === LAST, `last floor played ${reached}`);
  // The prison: the day settled, then bed and the next morning.
  s = await until(state, (x) => x.place === 'prison' && x.depth === 0 && x.day?.result, 120000, 250, 'the prison');
  log(`prison: day ${J(s.day)}`);
  const evs = await newEvents();
  log(`prison events: ${J(evs.map((e) => e.type))}`);
  ledger(s.day?.result);
  // Nobody came back (a wipe, a FINDING): the floor the crew was lost on is not finished (sim/run.gd "RC1").
  const wiped = s.day?.result?.wiped === true;
  if (s.me?.aboard) await stepOut();
  const bunk = s.bed?.bunk;
  if (bunk) {
    await cmd(`walkto 0 ${bunk[0]} ${bunk[1]} 3`);
    await until(state, (x) => x.bed?.atBunk === true || x.auto !== 'walking', 30000, 100, 'the bunk');
    await until(state, (x) => x.bed?.atBunk === true, 10000, 100, 'at the bunk');
    await cmd('use 1');
    await until(state, (x) => x.bed?.inBed === true, 8000, 80, 'in bed');
    await cmd('use 0');
  }
  // RC1, the next day starts at the next floor (sim/run.gd "RC1", on in the game's rooms): the floor after the deepest
  // one the crew rode away from, the one-Clinic rule honoured (after the Reactor that is floor 8, the next cycle's start);
  // after a wipe on floor LAST, that floor again.
  const MORNING = wiped ? LAST : nextStop(LAST);
  s = await until(state, (x) => (x.day?.index ?? 0) > day0 && x.depth >= 1 && x.phase === 'unloading', 150000, 250, 'the next morning');
  check(`the next morning: day 2 starts in the lift on floor ${MORNING} (${wiped ? `floor ${LAST} again: nobody came back from it` : `the one after floor ${LAST}, the deepest left`}) with every player on their feet`, (s.day?.index ?? 0) === day0 + 1 && s.depth === MORNING &&
    s.me?.status === 'ok' && (s.others ?? []).length === 3 && s.others.every((o) => o.status === 'ok'),
    `day ${s.day?.index}, depth ${s.depth} (${s.place}), me ${s.me?.status}, others ${J((s.others ?? []).map((o) => [o.id, o.status]))}`);
}

let crashed = null;
try { await main(); } catch (e) { crashed = e; }
check('the script ran to its end', crashed == null, crashed ? String(crashed.stack ?? crashed) : '');
try { await cmd('quit'); } catch { /* gone */ }
await sleep(1500);
stopAll();
await sleep(500);
const bad = out.filter((l) => /SCRIPT ERROR|^ERROR|\bERROR:/.test(l) && !/resources still in use at exit|Pages in use exist at exit|ObjectDB instances were leaked/.test(l));
check('no script error or ERROR line in the game\'s output', bad.length === 0, bad.slice(0, 6).join(' | '));
const mins = (Date.now() - t0) / 60000;
check(`the run took ${mins.toFixed(1)} min of wall clock, inside the budget of ${budgetMin}`, mins <= budgetMin);
if (saveLogs) { mkdirSync(saveLogs, { recursive: true }); writeFileSync(join(saveLogs, `game-${seed}.log`), out.join('\n')); }
for (const f of findings) console.log(`FINDING ${f.what}: ${f.detail}`);
console.log(`${skipped} not covered (SKIP)`);
console.log(`${passed} passed, ${failed} failed`);
process.exit(failed ? 1 : 0);
