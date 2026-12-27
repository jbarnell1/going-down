// The announcer's hints in the real game (docs/floors/announcer-hints.md, AH1), headless on the project
// (no window): PLAY ALONE with the floor quota capped for the test (`auto=1 quota=N`, as play_quota.mjs).
//   1. the night opens with the welcome, then the job line (hint_job), before any other hint (FT1);
//   2. at the lift before recording anything, call: refused, and the announcer says hint_call_dead;
//   3. record until the quota is met, call again: the car comes, and on its arrival the announcer says, in place of an
//      "arrived" line, what BANK and DOWN are (hint_vote) when the host has BANK open, else hint_board (FT1);
//   4. the announcer's history never has two lines overlapping in time, and every hint started with
//      nothing else playing (its own log).
// The gate keeps hints 30 s apart, so before each press the script waits until 30 s have passed since the
// last hint started (the gate's rule, not a workaround: a hint asked for sooner is refused by design).
// The two-client part of AH1's playthrough (one client left on the landing hears hint_left_you, the
// other hint_left_crew) is not in this script.
// Usage: node godot/tools/play_hints.mjs [--port=4466] [--quota=20]   ($GODOT names the engine)
import { spawn } from 'node:child_process';
import { connect } from 'node:net';
import { dirname, resolve } from 'node:path';
import { orderlyCell, watchSpots } from './orderly_spot.mjs';
import { chooseHide, getIn as carefulGetIn, hideForTheWait, hidesOf } from './careful.mjs';
import { fileURLToPath } from 'node:url';

const here = dirname(fileURLToPath(import.meta.url));
const project = resolve(here, '..');
const arg = (k, d) => (process.argv.find((a) => a.startsWith(`--${k}=`)) ?? `--${k}=${d}`).split('=')[1];
const port = Number(arg('port', 4466));
const cap = Number(arg('quota', 20));
const exe = process.env.GODOT || resolve(project, '..', 'tools', 'godot', 'Godot_v4.7.2-stable_win64_console.exe');
const consoleLines = [];
// BC1: assignments=0: this script calls the lift on a Clinic floor and does not do its required job (tools/play_desktop.mjs
// --quota=20 does it).
const game = spawn(exe, ['--headless', '--path', project, '--', 'auto=1', `quota=${cap}`, 'assignments=0', `testport=${port}`], { cwd: project, stdio: ['ignore', 'pipe', 'pipe'] });
const keep = (b) => { for (const l of b.toString().split(/\r?\n/)) if (l.trim()) consoleLines.push(l); };
game.stdout.on('data', keep);
game.stderr.on('data', keep);
let exited = false;
game.on('exit', () => { exited = true; });

let sock = null;
for (let i = 0; i < 300 && !sock && !exited; i++) {
  sock = await new Promise((res) => {
    const s = connect(port, '127.0.0.1', () => res(s));
    s.on('error', () => res(null));
  });
  if (!sock) await new Promise((r) => setTimeout(r, 150));
}
if (!sock) { console.log('could not reach the game\'s test channel', consoleLines.slice(-10)); game.kill(); process.exit(1); }
let buf = '';
const waiting = [];
sock.on('data', (d) => {
  buf += d.toString();
  let i;
  while ((i = buf.indexOf('\n')) >= 0) {
    const line = buf.slice(0, i);
    buf = buf.slice(i + 1);
    waiting.shift()?.(line);
  }
});
const cmd = (c) => new Promise((res) => { waiting.push(res); sock.write(c + '\n'); });
const wait = (ms) => new Promise((r) => setTimeout(r, ms));
const results = [];
const check = (name, ok, detail = '') => {
  results.push({ name, ok, detail });
  console.log(`${ok ? 'PASS' : 'FAIL'} ${name}${detail ? ` (${detail})` : ''}`);
};
const state = async () => JSON.parse(await cmd('state'));
const until = async (pred, ms = 30000, every = 100) => {
  const end = Date.now() + ms;
  let s = await state();
  while (!pred(s) && Date.now() < end) {
    await wait(every);
    s = await state();
  }
  return s;
};
const walk = async (level, x, y, pace = 6) => {
  await cmd(`walkto ${level} ${x} ${y} ${pace}`);
  await wait(200);
  return until((s) => s.auto !== 'walking', 60000);
};
// Every hint started in the log so far (the log is the newest 60 entries; collected as we go).
const starts = [];
const seen = new Set();
const collect = (s) => {
  for (const e of s.client.hintLog ?? []) {
    const k = `${e.what}|${e.moment}|${e.at}`;
    if (seen.has(k)) continue;
    seen.add(k);
    if (e.what === 'started') starts.push(e);
  }
};
// Waits until the gate's 30 s between hints has passed (the announcer's clock is the engine's ms).
const quietGate = async () => {
  for (;;) {
    const s = await state();
    collect(s);
    const h = s.client.history;
    const lastHint = [...h].reverse().find((x) => x.hint);
    const playing = h.length > 0 && h[h.length - 1].end < 0;
    const now = JSON.parse(await cmd('clock')).ms;
    // A hint still waiting in the queue (asked for, not yet started or expired) comes first.
    const log = s.client.hintLog ?? [];
    const lastAsk = [...log].reverse().find((e) => e.what === 'requested');
    const pending = lastAsk && !log.some((e) => e.at >= lastAsk.at && e.moment === lastAsk.moment && (e.what === 'started' || e.what === 'expired'));
    if (!playing && !pending && (!lastHint || now - lastHint.at > 31000)) return s;
    await wait(500);
  }
};
const spokenAfter = (s, at) => s.client.history.filter((h) => h.at >= at).map((h) => h.id);

// ---- Start: PLAY ALONE, keep the face, wait for the run.
for (let i = 0; i < 200; i++) {
  if ((await cmd('ui alone')) === 'ok') break;
  await wait(100);
}
for (let i = 0; i < 50; i++) {
  if (JSON.parse(await cmd('screen')).screen === 'face') break;
  await wait(100);
}
await cmd('draw done');
let s = await until((s) => s.phase !== undefined, 30000);
await cmd('click');
const plan = JSON.parse(await cmd('plan'));
const car = plan.car;
s = await until((s) => s.phase === 'unloading' && s.client.doors > 0.95, 20000);
check('the run has the quota on, capped for the test', s.quota?.host?.needed === cap && s.depth === 1, `quota ${JSON.stringify(s.quota?.host)}`);
check('hints are on in a test run, with no record', s.client.hintsOn === true);

// ---- 1. The job line: asked for as the first doors open, said as soon as the welcome is over.
s = await until((s) => { collect(s); return starts.some((e) => e.moment === 'hint_job'); }, 25000, 100);
const jobAt = s.client.history.findIndex((h) => h.id.startsWith('hint_job_'));
const welcomeAt = s.client.history.findIndex((h) => h.id.startsWith('board_'));
check('the night opens with the welcome, then the job line, before any other hint', jobAt > 0 && welcomeAt >= 0 && welcomeAt < jobAt && starts[0]?.moment === 'hint_job',
  `said: ${s.client.history.map((h) => h.id).join(', ') || 'nothing'}; hints started: ${starts.map((e) => e.moment).join(', ') || 'none'}`);

// ---- 2. Out to the landing, then call too early.
await cmd('move 1 0 0 0');
s = await until((s) => !s.me.aboard && Math.hypot(s.me.x - car.doorX, s.me.z - car.doorZ) > 1.6, 5000, 50);
await cmd('stopmove');
s = await until((s) => s.phase === 'away', 20000, 100);
await walk(plan.landing.level, plan.landing.x, plan.landing.y, 6);
s = await state();
await cmd(`face ${s.quota.at[0]} ${s.quota.at[2]} ${s.quota.at[1]}`);
s = await until((s) => s.me.canCall === true, 3000, 50);
s = await quietGate();
const t1 = JSON.parse(await cmd('clock')).ms;
const refused0 = s.events.callRefused ?? 0;
await cmd('call');
s = await until((s) => (s.events.callRefused ?? 0) > refused0, 3000, 30);
s = await until((s) => spokenAfter(s, t1).some((id) => id.startsWith('hint_call_dead_')), 9000, 100);
collect(s);
check('call before the quota: refused, and the announcer says hint_call_dead', spokenAfter(s, t1).some((id) => id.startsWith('hint_call_dead_')),
  `spoken since: ${spokenAfter(s, t1).join(', ') || 'nothing'}; subtitle "${s.client.subtitle}"; log ${JSON.stringify((s.client.hintLog ?? []).slice(-4))}`);

// ---- 3. Record until the quota is met (as play_quota.mjs).
const S = 2;
// Where the Orderly really starts: the rules' body (a seeded cell deep in the dirty part since the Orderly fix, OR2),
// not the plan's entityStart; the cells to watch it from are tools/orderly_spot.mjs's (the rules say which sees it).
s = await state();
const es = orderlyCell(s, S);
const watchFrom = watchSpots(plan, es);
console.log('watch the Orderly from', JSON.stringify(watchFrom.slice(0, 3)), `(${watchFrom.length} spots)`);
let met = null;
for (let round = 0; round < 5 && !met; round++) {
  if (round === 0) {
    for (const [i, p] of watchFrom.slice(0, 12).entries()) {
      await cmd(`teleport ${es.level} ${p.x} ${p.y}`);
      await wait(200);
      const now = (await state()).orderly;
      await cmd(`face ${now.x} ${now.z} ${(now.pose?.y ?? es.level * 3.2) + 1.4}`);
      s = await until((s) => s.orderly.seeing === true, i === 0 ? 3000 : 1500, 50);
      if (s.orderly.seeing === true) break;
    }
  }
  await wait(200);
  s = await state();
  await cmd(`face ${s.orderly.x} ${s.orderly.z} ${(s.orderly.pose?.y ?? es.level * 3.2) + 1.4}`);
  s = await until((s) => s.orderly.seeing === true, 3000, 50);
  await wait(800);
  await cmd(`face ${2 * s.me.x - s.orderly.x} ${2 * s.me.z - s.orderly.z}`);
  await cmd('raise 1');
  s = await until((s) => (s.inst?.needle === 'recording' && s.inst.value > 25) || s.orderly.distance < 3.5, 9000, 50);
  await cmd(`face ${s.orderly.x} ${s.orderly.z} ${(s.orderly.pose?.y ?? 0) + 1.3}`);
  s = await until((s) => (s.tapes.count > 0 && s.inst?.needle !== 'recording') || (s.events.quotaMet ?? 0) > 0, 6000, 50);
  await cmd('raise 0');
  s = await until((s) => (s.events.quotaMet ?? 0) > 0, 2500, 50);
  collect(s);
  if ((s.events.quotaMet ?? 0) > 0) met = s;
}
check('recorded: the floor quota is met', met !== null, met ? JSON.stringify(met.quota.host) : 'never met');
if (!met) await finish();

// ---- 4. Call once met: the car comes; on arrival the BANK and DOWN line, or hint_board while BANK is locked, in place of
// "arrived". First past the hide
// nearest the lift (its prompt says hint_hide now, not while the car comes), then the call, then into it.
// The hide to wait in is chosen the careful way (tools/careful.mjs: well clear of the Orderly, which is awake and
// near by now, not the one nearest the lift): in its view the entry gives the hide a reason and it looks in.
s = await state();
const hide = chooseHide(await hidesOf({ cmd }), s);
// Every wait for the gate is spent inside the hide, where the Orderly cannot take you.
const hideHeard = (s) => (s.client.hintLog ?? []).some((e) => e.moment === 'hint_hide' && e.what === 'started') || starts.some((e) => e.moment === 'hint_hide');
const getIn = () => carefulGetIn({ cmd, state, wait, until }, hide, 9);
const getOut = async () => {
  await cmd('hide');
  return until((s) => (s.mySeek?.phase ?? 'out') === 'out', 4000, 50);
};
if (hide) {
  s = await getIn();
  collect(s);
  s = await quietGate();
  if (!hideHeard(s)) {
    // Out again with the gate quiet: the prompt shows and its hint plays now.
    s = await getOut();
    s = await until((s) => hideHeard(s), 4000, 100);
    collect(s);
    s = await getIn();
    s = await quietGate();
  }
  console.log(`  hide prompt hint: ${JSON.stringify(starts.filter((e) => e.moment === 'hint_hide'))}`);
  s = await getOut();
}
s = await walk(plan.landing.level, plan.landing.x, plan.landing.y, 9);
if (s.client.caught) s = await until((s) => !s.client.noise, 4000);
s = await state();
await cmd(`face ${s.quota.at[0]} ${s.quota.at[2]} ${s.quota.at[1]}`);
s = await until((s) => s.me.canCall === true, 3000, 50);
if (!hide) s = await quietGate();
await cmd('call');
s = await until((s) => s.phase === 'coming', 3000, 50);
check('call once met: the car is coming', s.phase === 'coming');
// The call is loud and the Orderly comes (now from its far start, hunting): wait for the car the careful way
// (tools/careful.mjs, as playthrough.mjs does): watch it in the light, and get into a hide well clear of it,
// where it did not see you get in. The script's own old hide (the one nearest the lift, entered and left
// before, in the Orderly's view) had a reason on it, and the Orderly rightly looked in and caught.
const ctx = { cmd, state, wait, until };
await cmd('timescale 2');
const hid = await hideForTheWait(ctx);
console.log(`  waiting for the car: ${hid.hide ? `in ${hid.hide.kind} ${hid.hide.id}, ${hid.note}` : `no hide, ${hid.note}`}`);
s = await state();
const comeEnd = Date.now() + 120000;
while (s.phase === 'coming' && Date.now() < comeEnd) {
  if (hid.hide && (s.mySeek?.phase ?? 'out') === 'out' && s.me.status === 'ok' && s.dark) {
    s = await carefulGetIn(ctx, hid.hide);
  } else if ((s.mySeek?.phase ?? 'out') === 'out') {
    await cmd(`face ${s.orderly.x} ${s.orderly.z} ${(s.orderly.pose?.y ?? 0) + 1.4}`);
  }
  await wait(30);
  s = await state();
}
await cmd('timescale 1');
check('waiting for the car: still on my feet when it arrives', s.me.status === 'ok' && (s.events.wiped ?? 0) === 0, `status ${s.me.status}, phase ${s.phase}`);
const arrivedAt = JSON.parse(await cmd('clock')).ms;
// FT1: BANK is explained where it can be chosen; while the day is still owed the line is about boarding.
const bankOpen = s.dayLock?.host ? s.dayLock.host.locked === false : true;
const want = bankOpen ? 'hint_vote_' : 'hint_board_';
s = await until((s) => spokenAfter(s, arrivedAt - 500).some((id) => id.startsWith('hint_vote_') || id.startsWith('hint_board_') || id.startsWith('arrived_')), 14000, 100);
collect(s);
const atArrival = spokenAfter(s, arrivedAt - 500);
check(`the car arrives with BANK ${bankOpen ? 'open' : 'locked'}: the announcer says ${want.slice(0, -1)} (after "lights" if the blackout was on), and no arrived line`, atArrival.some((id) => id.startsWith(want)) && !atArrival.some((id) => id.startsWith('arrived_')),
  `spoken at the arrival: ${atArrival.join(', ') || 'nothing'}; log ${JSON.stringify((s.client.hintLog ?? []).slice(-4))}`);
await finish();

async function finish() {
  s = await state();
  collect(s);
  const h = s.client.history;
  let overlaps = 0;
  for (let i = 1; i < h.length; i++) if (h[i - 1].end < 0 || h[i].at < h[i - 1].end) overlaps++;
  check('the announcer\'s history: no two lines overlap in time', overlaps === 0, `${h.length} lines: ${h.map((x) => `${x.id}@${x.at}-${x.end}`).join(' ')}`);
  check('every hint started with nothing else playing', starts.length > 0 && starts.every((e) => !e.busy), `${starts.length} hints started: ${starts.map((e) => e.moment).join(', ')}`);
  const errors = consoleLines.filter((l) => /SCRIPT ERROR|ERROR:/.test(l));
  check('no script errors', errors.length === 0, errors.slice(0, 3).join(' | '));
  const failed = results.filter((r) => !r.ok).length;
  console.log(`${results.length - failed}/${results.length} passed`);
  sock.write('quit\n');
  await wait(800);
  if (!exited) game.kill();
  sock.destroy();
  process.exit(failed ? 1 : 0);
}
