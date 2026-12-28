// First copied from the client trial on 16 Nov 2026; this file is now edited here (see godot/README.md).
// The scripted playthrough of the Windows build (tools/play_desktop.mjs; tools/play_web.mjs still runs it on a browser
// build made by name): step out, the clean side, the corrupted side, the Orderly's corridor,
// watch it (it does not move), turn away (it moves), take a reading, call the lift, back off in the blinks,
// get into a hide at the blackout warning (tools/careful.mjs: alone a catch is the wipe since the owner's
// 17 Nov changes), come back when the lights return, board on BANK, bank and ride UP to the prison; read the
// report board, the shop and skill teller windows, hold F at your bunk, the bed count, lights out, wake on day 2
// on the floor after floor 1 (RC1); that day rides DOWN, and on the next floor the camera drops for creeping and
// for being down (with the eye sent checked every frame). On the Playroom, where RC1 ends that ride, a catch is the
// Minder's grab (North Star A11) and the screen is the held view, with no drop to the floor.
// Every step is asserted from the rules' state as the bridge reports it; a picture at each step.
// driver: { cmd(text) -> reply, screenshot(path), wait(ms), close(), consoleLines: [] }
// opts: { shots (folder), only, report (file name), firstFrameMs, busPeaks (desktop: assert sound by bus), noPictures (no
//   window: nothing is drawn, so no picture is saved or measured), quota (N: the game runs with the floor quota on, capped
//   at N. The call is refused before a reading and accepted after it, BANK is refused because the day's quota is not met,
//   and the run ends on the floor below, where the count starts again), job (BC1: floor 1's required job is on, and is
//   done over the test channel before the call: tools/bed_job.mjs) }
import { doBedCount } from './bed_job.mjs';
import { mkdirSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { chooseHide, getIn, getOut, hideForTheWait, hidesOf, safeHide } from './careful.mjs';
import { orderlyCell, watchSpots } from './orderly_spot.mjs';

// OC1, one Clinic floor per descent (sim/run.gd "OC1", on in the game's rooms): the floor after floor 1 is not the
// second Clinic (floor 2) but the Annex, floor 3. CLINIC_ONCE=0 (with the game started with clinic_once=0): floor 2.
// (sim/places.gd next_depth; the second Clinic is floor 2 of the first cycle, the only one this script reaches.)
const nextDepth = (d) => (process.env.CLINIC_ONCE !== '0' && d + 1 === 2 ? 3 : d + 1);

export async function playthrough(driver, opts) {
const shots = opts.shots;
const only = opts.only ?? '';
// RC1, the next day starts at the next floor (sim/run.gd "RC1", on in the game's rooms; ?resume_floors=0 turns it
// off): day 1 banks from floor 1, so the morning of day 2 is the floor after it, and day 2's ride down goes one
// further. Off: day 2 starts on floor 1 again, as before.
const resumeOn = !/[?&]resume_floors=0/.test(opts.query ?? '');
const MORNING = resumeOn ? nextDepth(1) : 1;
const NEXT_FLOOR = nextDepth(MORNING);
mkdirSync(shots, { recursive: true });
const cmd = driver.cmd;
let caughtShots = 0;
const picture = async (file) => {
  if (opts.noPictures) return;
  await driver.screenshot(join(shots, file));
  console.log('  shot', file);
};
const state = async () => {
  const s = JSON.parse(await cmd('state'));
  // Being taken is up to the Orderly, not the script: picture it whenever it happens (first time only).
  if (s.client.noise && caughtShots === 0) {
    caughtShots = 1;
    await driver.wait(700); // past the hard cut to black, into the noise
    await picture('caught-1-noise.png');
  } else if (s.client.wentDown && caughtShots === 1) {
    caughtShots = 2;
    await picture('caught-2-went-down.png');
  }
  return s;
};
const wait = (ms) => driver.wait(ms);
let shotN = 0;
const results = [];
const shot = async (name) => {
  shotN++;
  const file = `${String(shotN).padStart(2, '0')}-${name}.png`;
  await picture(file);
  return file;
};
const check = (name, ok, detail = '') => {
  results.push({ name, ok, detail });
  console.log(`${ok ? 'PASS' : 'FAIL'} ${name}${detail ? ` (${detail})` : ''}`);
};
/** Polls the state until `pred` holds (or times out); returns the last state. */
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

// Sound, by measurement (desktop): the loudest each bus got over a short window, in dB.
const soundLog = [];
const soundCheck = async (name, bus, ms) => {
  if (!opts.busPeaks) return;
  let best = -200;
  const end = Date.now() + ms;
  while (Date.now() < end) {
    const p = JSON.parse(await cmd('peaks'));
    best = Math.max(best, p[bus] ?? -200);
    await driver.wait(40);
  }
  soundLog.push({ name, bus, db: Math.round(best * 10) / 10 });
  check(name, best > -60, `${bus} bus peak ${best.toFixed(1)} dB`);
};

const plan = JSON.parse(await cmd('plan'));
const W = plan.width;
const H = plan.height;
const S = 2;
const cellAt = (lv, x, y) => (x < 0 || y < 0 || x >= W || y >= H ? 'void' : plan.cells[lv][y * W + x]);
const dist = (lv, x, y) => plan.liftDist[lv * W * H + y * W + x];
const maxDist = Math.max(...plan.liftDist);
const centre = (x, y) => ({ x: (x + 0.5) * S, z: (y + 0.5) * S });
console.log(`plan ${W}x${H}, landing ${JSON.stringify(plan.landing)}, Orderly starts ${JSON.stringify(plan.entityStart)}, max walking distance ${maxDist} cells`);

// ---- 1. In the car, doors opening.
let s = await until((s) => s.phase === 'unloading' && s.client.doors > 0.95, 15000);
check('starts in the car, doors open onto the floor', s.me.aboard === true && s.doorsOpen === true, `phase ${s.phase}, doors ${s.client.doors.toFixed(2)}`);
// The browser build's start-up helper (tools/web_ready.mjs), when the build has one: nearly every graphics program this
// floor needs was ready made, so the page does not freeze while the engine makes them.
if (opts.programs) {
  const g = await opts.programs();
  if (g) check('the graphics programs were ready before the floor needed them', g.used >= 60 && g.missed * 5 <= g.used, `${g.used} ready made, ${g.missed} made on the spot, of ${g.listed} listed`);
  else console.log('  SKIP the ready-made graphics programs: this build was exported without them (no graphics card)');
}
await shot('in-the-car');
// The car (North Star C5, V9): 4 m by 4 m with a 1.8 m door by the rules, and drawn that size, its floor
// painted into a BANK half and a DOWN half 2 m wide each (measured from the lift's meshes on this screen).
{
  const car = plan.car;
  const d = s.client.lift ?? {};
  const near = (a, b, e) => typeof a === 'number' && Math.abs(a - b) <= e;
  check('the car is 4 m by 4 m with a 1.8 m door, and drawn that size with 2 m BANK and DOWN halves',
    car.width === 4 && car.depth === 4 && near(car.doorWidth, 1.8, 1e-9) && near(d.width, car.width, 0.15) && near(d.depth, car.depth, 0.15)
      && near(d.doorway, car.doorWidth, 0.01) && near(d.bank, car.width / 2, 0.06) && near(d.down, car.width / 2, 0.06),
    `rules ${car.width} x ${car.depth} m, door ${car.doorWidth} m; drawn ${JSON.stringify(d)}`);
  // From the back of the car, facing the doors and looking down: both halves and the doorway.
  await cmd('move -1 0 0 0');
  await until((t) => Math.abs((t.me.x - car.doorX) * car.inX + (t.me.z - car.doorZ) * car.inZ) > 3.3, 2500, 30);
  await cmd('stopmove');
  await cmd(`look ${(Math.atan2(car.inX, car.inZ) * 180) / Math.PI} -30`);
  await wait(400);
  await shot('car-inside-bank-down');
  await cmd(`look ${(Math.atan2(car.inX, car.inZ) * 180) / Math.PI} 0`);
}

// ---- 2. Step out.
await cmd('move 1 0 0 0');
s = await until((s) => !s.me.aboard && Math.hypot(s.me.x - plan.car.doorX, s.me.z - plan.car.doorZ) > 1.6, 5000, 50);
await cmd('stopmove');
check('steps out of the car with the rules moving the body', s.me.aboard === false, `at ${s.me.x.toFixed(2)}, ${s.me.z.toFixed(2)}`);
await wait(400);
await shot('stepped-out-clean-side');
await soundCheck("the announcer's welcome is heard", 'Voice', 2500);
await soundCheck('the light hum is heard', 'Ambience', 1500);

// ---- 3. The clean side and the corrupted side: sightlines by mean walking distance from the lift.
const mean = (sl) => {
  let n = 0;
  let sum = 0;
  for (let x = Math.min(sl.x1, sl.x2); x <= Math.max(sl.x1, sl.x2); x++)
    for (let y = Math.min(sl.y1, sl.y2); y <= Math.max(sl.y1, sl.y2); y++) {
      const d = dist(sl.level, x, y);
      if (d >= 0) { sum += d; n++; }
    }
  return n ? sum / n / maxDist : 0;
};
// Where the Orderly really starts: the rules' body at the first state (it waits where the floor began). Since the
// Orderly fix (OR2, sim/orderly_fix.gd, the owner's 20 Nov playtest) that is a seeded cell deep in the dirty part,
// not the plan's entityStart, which the script used before.
const es = orderlyCell(s, S);
console.log(`the Orderly waits at ${JSON.stringify(es)} (the plan's old start ${JSON.stringify(plan.entityStart)}), mode ${s.orderly.mode}`);
check('the Orderly starts in the dirty part, waiting', s.orderly.mode === 'waiting' && dist(es.level, es.x, es.y) >= 0.6 * maxDist - 1e-9,
  `walk ${dist(es.level, es.x, es.y)} of ${maxDist} cells from the lift`);
const farFromOrderly = (sl) => Math.hypot((sl.x1 + sl.x2) / 2 - es.x, (sl.y1 + sl.y2) / 2 - es.y) * S > 26 || sl.level !== es.level;
const lines = plan.sightlines.map((sl) => ({ ...sl, c: mean(sl) }));
const clean = lines.filter((l) => l.level === 0 && l.length >= 6).sort((a, b) => a.c - b.c)[0];
const corrupt = lines.filter((l) => l.length >= 5 && farFromOrderly(l)).sort((a, b) => b.c - a.c)[0];
const lookAlong = async (sl, fromNear = true) => {
  const d1 = dist(sl.level, sl.x1, sl.y1);
  const d2 = dist(sl.level, sl.x2, sl.y2);
  const a = (d1 <= d2) === fromNear ? { x: sl.x1, y: sl.y1 } : { x: sl.x2, y: sl.y2 };
  const b = a.x === sl.x1 && a.y === sl.y1 ? { x: sl.x2, y: sl.y2 } : { x: sl.x1, y: sl.y1 };
  await cmd(`teleport ${sl.level} ${a.x} ${a.y}`);
  await wait(150);
  const p = centre(b.x, b.y);
  await cmd(`face ${p.x} ${p.z}`);
  await wait(900);
};
await lookAlong(clean, true);
s = await state();
check('clean side: near the lift', clean.c < 0.35, `mean corruption ${clean.c.toFixed(2)}`);
await shot('clean-corridor');
await lookAlong(corrupt, false);
s = await state();
check('corrupted side: far from the lift', corrupt.c > 0.6, `mean corruption ${corrupt.c.toFixed(2)}, light level ${s.client.light}`);
await shot('corrupted-corridor');
if (only === 'first') { await finish(); }

// ---- 3b. With the floor quota on: at the lift with nothing recorded, the panel counts from nothing and the call is refused.
const quotaN = opts.quota ?? 0;
const JOB_WORDS = {
  1: { open: 'BEDS NOT DONE.', not: 'THE BED COUNT IS NOT DONE.' },
  3: { open: 'FORM NOT DONE.', not: 'TWO SIGNATURES ARE NOT DONE.' },
  4: { open: 'TRACK NOT DONE.', not: 'MISSING PIECE NOT DONE.' },
  5: { open: 'TAG NOT HUNG.', not: 'THE RING TEST IS NOT DONE.' },
  6: { open: 'CALL LINE DEAD.', not: 'THE CALL LINE IS DEAD.' },
};
const refusedCall = async (where, landing) => {
  // BC1, AX1: with the floor's required job on, the panel and the refusal name both. Which floor has which job stands
  // here on its own, not read from the game, so that a floor that loses its job is found.
  const job = opts.job ? JOB_WORDS[(await state()).depth] : undefined;
  const missing = job ? { panel: `PAY 0 OF ${quotaN}. ${job.open}`, flash: `${quotaN} MORE TO RECORD. ${job.not}` }
    : { panel: `RECORDED 0 OF ${quotaN}`, flash: `NOT YET: 0 OF ${quotaN}` };
  await until((s) => s.phase === 'away', 20000, 100);
  await cmd(`teleport ${landing.level} ${landing.x} ${landing.y}`);
  await wait(200);
  let q = await state();
  await cmd(`face ${q.quota.at[0]} ${q.quota.at[2]} ${q.quota.at[1]}`);
  q = await until((s) => s.me.canCall === true && s.quota?.panel === missing.panel, 3000, 50);
  check(`${where}, nothing recorded: the host wants ${quotaN}, and the panel reads ${missing.panel}`,
    q.me.canCall === true && q.quota?.host?.needed === quotaN && q.quota.host.earned === 0 && q.quota.panel === missing.panel,
    `can call ${q.me.canCall}, host ${JSON.stringify(q.quota?.host)}, panel "${q.quota?.panel}"`);
  const refused = q.events.callRefused ?? 0;
  const called = q.events.called ?? 0;
  await cmd('call');
  q = await until((s) => (s.events.callRefused ?? 0) > refused, 3000, 30);
  await soundCheck(`${where}: the refusal's buzz is heard`, 'UI', 500);
  await wait(400);
  q = await state();
  check(`${where}: the call is refused, the car does not come, the panel says ${missing.flash}`,
    (q.events.callRefused ?? 0) === refused + 1 && (q.events.called ?? 0) === called && q.phase === 'away' && q.quota.view.lastFlash === missing.flash,
    `refusals ${q.events.callRefused ?? 0}, called ${q.events.called ?? 0}, phase ${q.phase}, flash "${q.quota.view.lastFlash}"`);
};
if (quotaN) await refusedCall('floor 1', plan.landing);

// ---- 4. The Orderly: stand down its sightline (or, off any listed one, an open line), up to 10 m off, and
// watch it. The far start is not always on a listed sightline (tools/orderly_spot.mjs); the rules say whether
// it is seen from a spot, and the first that sees it is used.
const watchFrom = watchSpots(plan, es);
console.log('watch the Orderly from', JSON.stringify(watchFrom.slice(0, 3)), `(${watchFrom.length} spots)`);
for (const [i, p] of watchFrom.slice(0, 12).entries()) {
  await cmd(`teleport ${es.level} ${p.x} ${p.y}`);
  await wait(200);
  const now = (await state()).orderly; // it may have woken and come on since the last try
  await cmd(`face ${now.x} ${now.z} ${(now.pose?.y ?? es.level * 3.2) + 1.4}`);
  s = await until((s) => s.orderly.seeing === true, i === 0 ? 4000 : 1500, 50);
  if (s.orderly.seeing === true) {
    console.log(`  watching from (${p.x},${p.y}), ${p.d.toFixed(1)} m (${p.how}), try ${i + 1}`);
    break;
  }
}
const o0 = { x: s.orderly.x, z: s.orderly.z };
check('the Orderly is in view and seen', s.orderly.seeing === true && s.orderly.drawn === true, `mode ${s.orderly.mode}, ${s.orderly.distance.toFixed(1)} m`);
// How it is drawn in the light (client/orderly_view.gd look): the blackout's frames are held to it (step 7).
const litLook = s.orderly.look ?? {};
await shot('orderly-watched');
// Keep watching for 2.5 s: it may wake (seen for a second), but it must not move.
let moved = 0;
for (let i = 0; i < 25; i++) {
  await wait(100);
  const t = await state();
  moved = Math.max(moved, Math.hypot(t.orderly.x - o0.x, t.orderly.z - o0.z));
  s = t;
}
check('watched, it does not move', moved < 1e-6 && s.orderly.held === true, `moved ${moved.toFixed(3)} m, mode ${s.orderly.mode}`);

// ---- 5. Turn away with the instrument up: it moves (and squeaks), the needle records; look back.
await cmd(`face ${2 * s.me.x - s.orderly.x} ${2 * s.me.z - s.orderly.z}`);
await cmd('raise 1');
s = await until((s) => s.orderly.moving === true, 4000, 50);
const sq = s.orderly.squeak;
await soundCheck('the squeak is heard while it moves unseen', 'Entity', 500);
await wait(600);
s = await state();
const moved2 = Math.hypot(s.orderly.x - o0.x, s.orderly.z - o0.z);
check('turned away, it moves (heard, not seen)', moved2 > 0.5 && sq.gain > 0, `moved ${moved2.toFixed(2)} m, squeak gain ${sq.gain.toFixed(2)}${sq.muffled ? ' muffled' : ''}`);
// Let it come on until the reading has built (or it gets too close for comfort).
s = await until((s) => (s.inst?.needle === 'recording' && s.inst.value > 30) || s.orderly.distance < 3.5, 8000, 50);
check('the instrument records while it moves (needle recording)', s.inst && s.inst.needle === 'recording', `needle ${s.inst?.needle}, value ${s.inst?.value.toFixed(1)}, rate ${s.inst?.rate.toFixed(1)}/s, tick ${s.inst?.tickHz.toFixed(1)} Hz, ${s.orderly.distance.toFixed(1)} m`);
await shot('turned-away-recording');
// Look back: it freezes at once.
await cmd(`face ${s.orderly.x} ${s.orderly.z} ${(s.orderly.pose?.y ?? 0) + 1.3}`);
s = await until((s) => s.orderly.seeing === true, 2000, 30);
const o1 = { x: s.orderly.x, z: s.orderly.z };
s = await until((s) => s.client.slipShown === true, 3000, 50);
check('the slip prints the first time the trait records', s.client.slip === 'recorded while: subject moving', `"${s.client.slip}"`);
await wait(1200);
await shot('orderly-closer-slip');
s = await state();
check('looked back, it stops', Math.hypot(s.orderly.x - o1.x, s.orderly.z - o1.z) < 1e-6 && s.orderly.held, `${s.orderly.distance.toFixed(1)} m away, mode ${s.orderly.mode}`);
s = await until((s) => s.tapes.count > 0, 5000, 100);
await cmd('raise 0');
check('the reading closes onto the tape (earnings on the display)', s.tapes.count > 0 && s.tapes.value > 0, `tapes ${s.tapes.count}, value ${s.tapes.value.toFixed(1)}, OSD "${s.client.tapeText}"`);
await wait(1000);
await shot('reading-on-tape');

// ---- 6. Back to the lift (backing away from it, still watching, then the rules' path), call it.
s = await walk(plan.landing.level, plan.landing.x, plan.landing.y, 9);
console.log(`  walk to the landing: ${s.auto}, at L${s.me.cell.level} (${s.me.cell.x},${s.me.cell.y}), caught ${s.client.caught}, orderly ${s.orderly.mode}`);
if (s.client.caught) await until((s) => !s.client.noise, 4000);
await cmd(`face ${plan.car.doorX} ${plan.car.doorZ} 2.0`);
s = await until((s) => s.me.canCall === true, 3000);
check('at the lift, the call button is in reach', s.me.canCall === true, `phase ${s.phase}, prompt "${s.client.prompt}", at (${s.me.cell.x},${s.me.cell.y})`);
if (opts.job) {
  // BC1: the pay is there and the floor's required job is not: the car does not come, and the panel names the job.
  check('the pay is met and the job is not: the panel says so, and the voice does not tell anybody to call',
    s.quota.host.earned >= quotaN && s.quota.panel === 'PAY MET. BEDS NOT DONE.' && !s.client.spoken.some((id) => id.startsWith('quota_')), `panel "${s.quota.panel}"`);
  const refused = s.events.callRefused ?? 0;
  await cmd('call');
  s = await until((s) => (s.events.callRefused ?? 0) > refused, 3000, 30);
  await wait(300);
  s = await state();
  check('the call is refused for the job', s.phase === 'away' && s.quota.view.lastFlash === 'THE BED COUNT IS NOT DONE.', `phase ${s.phase}, flash "${s.quota.view.lastFlash}"`);
  const done = await doBedCount(cmd, wait, { plan, log: (l) => console.log('  ' + l) });
  check('the bed count is done by hand: the register, the bands, the false bed voided', done.ok, `${done.why}; ${done.read} of ${done.of} bands, ${done.startles} sprang up, ${done.seconds} s, prompts ${JSON.stringify(done.prompts)}`);
  s = await state();
  check('nobody is down for it', s.client.caught !== true && s.client.wentDown !== true, `phase ${s.phase}`);
  await cmd('nerveset 100');
  await cmd(`residentto ${es.level} ${es.x * S + 1} ${es.y * S + 1}`);
  s = await walk(plan.landing.level, plan.landing.x, plan.landing.y, 9);
  await cmd(`face ${plan.car.doorX} ${plan.car.doorZ} 2.0`);
  s = await until((s) => s.me.canCall === true, 3000);
}
if (quotaN) {
  const said = s.client.spoken.find((id) => id.startsWith('quota_'));
  check('the reading meets the quota: the host says so once, the announcer too, and the panel reads QUOTA MET. CALL THE CAR.',
    s.events.quotaMet === 1 && s.quota.host.earned >= quotaN && said !== undefined && s.quota.panel === 'QUOTA MET. CALL THE CAR.',
    `quotaMet ${s.events.quotaMet ?? 0}, host ${JSON.stringify(s.quota.host)}, spoken ${said ?? 'no quota line'}, panel "${s.quota.panel}"`);
}
await cmd('call');
s = await until((s) => s.phase === 'coming', 3000, 50);
const calledAt = s.t;
check('the call: the car is coming, the indicator shows where it starts', s.phase === 'coming' && s.call && s.call.floorsAway > 0, `floors away ${s.call?.floorsAway}, eta ${s.call?.eta?.toFixed(1)} s, indicator ${s.client.indicator}`);
console.log(`  at the call the Orderly is ${s.orderly.distance.toFixed(1)} m away (L${s.orderly.level}, ${s.orderly.mode})`);
// The picture at once, then on with the wait while the announcer is listened for (desktop: 4 s of bus peaks,
// sampled alongside; the test channel answers in order). Standing at the lift for those 4 s is how the
// final desktop runs before this change were caught, before they reached a hide: with the owner's 17 Nov
// rules nobody stands still in the open after calling.
await shot('called-indicator');
s = await state();
if (s.orderly.level === s.me.level && s.orderly.distance < 30) await cmd(`face ${s.orderly.x} ${s.orderly.z} ${(s.orderly.pose?.y ?? 0) + 1.6}`);
const announcer = soundCheck('the announcer answers the call', 'Voice', 4000);
// ---- 7. The wait, played the way a person would: watch the Orderly when it is in view (it freezes),
// back off down the clean corridor while a blink is warned or on, and get into a hide for the blackout.
// Since the owner's 17 Nov changes the blackout is longer (T20c) and the Orderly hunts faster (T20h), and
// alone a catch is down, out and the wipe (T8a/T8c): running down the corridor no longer outlasts it, as
// this script used to (17 Nov, the rules alone with the game's flags, 10 seeds each on a Clinic and an Annex:
// standing at the lift through the wait, watching the Orderly or not, 18 of 20 caught; in a hide entered
// unseen, 0 of 20). A careful player gets into a hide it cannot see them get into (T19b; found only
// if it saw you get in), the quiet way, and stays in until the lights come back with the car: in a lit
// stretch, with the Orderly watched (frozen) and well away from the hide (tools/careful.mjs), as soon as
// there is one: standing in the open through the blinks is how this script was caught (a blink is 1 to 6 s
// and the paced Orderly hunts at 3.8 m/s). If no such moment comes before the blackout warning, the best hide left
// at the warning.
const ctx = { cmd, state, wait, until };
const hidesHere = await hidesOf(ctx);
let waitHide = null;
const far = (() => {
  // The walkable level-0 cell at about 18 cells' walk from the lift, farthest from the Orderly's start.
  let best = null;
  for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) {
    const d = dist(0, x, y);
    if (d < 14 || d > 22 || cellAt(0, x, y) !== 'corridor') continue;
    const k = Math.hypot(x - es.x, y - es.y);
    if (!best || k > best.k) best = { x, y, k };
  }
  return best;
})();
console.log('  refuge cell', JSON.stringify(far));
let sawBlink = false;
let fleeing = false;
const watchOrderly = async (s) => {
  if (s.orderly.level === s.me.level && s.orderly.distance < 30) await cmd(`face ${s.orderly.x} ${s.orderly.z} ${(s.orderly.pose?.y ?? 0) + 1.6}`);
};
s = await state();
let hideNote = '';
let noneNote = false;
while (s.phase === 'coming' && !(s.warn && s.blink?.blackout)) {
  if (s.dark && !s.blackout) sawBlink = true;
  if (s.mySeek?.phase !== 'inside') {
    if ((s.warn || s.dark) && !fleeing) {
      await cmd(`walkto 0 ${far.x} ${far.y} 5`);
      fleeing = true;
    } else if (!s.warn && !s.dark && fleeing) {
      await cmd('stopwalk');
      fleeing = false;
    }
    if (!fleeing && !s.client.noise) {
      await watchOrderly(s);
      // Within 30 m (as tools/careful.mjs hideForTheWait): on some floors no hide nearer the lift is clear of it.
      // With none clear that near, one up to 60 m out (still away from it: safeHide wants its front further
      // from the Orderly than we are): standing at the lift through the blinks is how this script was caught
      // on 17 Nov when the Orderly came down by the one near hide (desktop, final run before this change).
      const h = waitHide ? null : safeHide(hidesHere, s, 30) ?? safeHide(hidesHere, s, 60);
      if (!h && !waitHide && !noneNote) {
        noneNote = true;
        console.log(`  no hide clear of the Orderly within 60 m yet: it is at L${s.orderly.level} (${s.orderly.x.toFixed(1)}, ${s.orderly.z.toFixed(1)}), ${s.orderly.distance.toFixed(1)} m away; we are at (${s.me.x.toFixed(1)}, ${s.me.z.toFixed(1)})`);
      }
      if (h) {
        waitHide = h;
        hideNote = `lit, ${(s.t - calledAt).toFixed(1)} s after the call, the Orderly ${s.orderly.distance.toFixed(1)} m away (${s.orderly.seeing ? 'watched' : 'not in view'})`;
        s = await getIn(ctx, h);
        continue;
      }
    }
  }
  await wait(60);
  s = await state();
}
await announcer;
check('blinks before the blackout (it moves in them, frozen again when the lights return)', sawBlink && (s.events.blinkStart ?? 0) > 0, `blink starts ${s.events.blinkStart ?? 0}, caught ${s.events.caught ?? 0} times`);
check('the blackout warning', s.warn === true && s.blink?.blackout === true, `phase ${s.phase}`);
await shot('blackout-warning');
if (s.mySeek?.phase !== 'inside') {
  waitHide = chooseHide(hidesHere, s);
  hideNote = `at the blackout warning, the Orderly ${s.orderly.distance.toFixed(1)} m away`;
  if (waitHide) s = await getIn(ctx, waitHide);
}
console.log(`  hid in ${JSON.stringify(waitHide)}: ${hideNote}`);
check('in a hide for the blackout, unseen getting in (no reason to look in)', s.mySeek?.phase === 'inside' && s.me.status === 'ok' && (s.events.reason ?? 0) === 0,
  `hide ${waitHide?.id} (${waitHide?.kind}), got in ${hideNote}; phase ${s.mySeek?.phase}, status ${s.me.status}, reasons ${s.events.reason ?? 0}`);
s = await until((s) => s.blackout === true && s.client.emergency >= 1, 8000, 50);
check('the blackout: dark, emergency lighting on', s.blackout && s.client.emergency >= 1, `emergency ${s.client.emergency}`);
await wait(200);
await shot('blackout-emergency-strips');
// The player's brightness (client/brightness.gd, the tape's last step) is clamped so that at its top the
// blackout is still dark: the mean of this blackout frame at the lowest, the default and the highest setting.
// Measured on the picture as the tape draws it: the crisp layers over it (the display, the hide's dark
// inside, which the setting does not change) are hidden for these three frames.
if (opts.noPictures) {
  console.log('  SKIP the brightness range on the blackout\'s picture: no window, nothing is drawn (the brightness sums are proved by prop_brightness_curve in the quick tests; without --headless=1 this measures the picture)');
} else {
  const luma = {};
  await cmd('overlays 0');
  for (const [name, level] of [['min', 0], ['max', 20], ['default', 10]]) {
    await cmd(`brightness ${level}`);
    await wait(150);
    luma[name] = JSON.parse(await cmd('luma'));
    await shot(`blackout-brightness-${name}`);
  }
  await cmd('overlays 1');
  const f = (k) => `${luma[k].mean.toFixed(4)} (linear ${luma[k].linear.toFixed(4)})`;
  const up = luma.max.mean / luma.default.mean;
  const down = luma.min.mean / luma.default.mean;
  check('the brightness range keeps the blackout dark (max at most about 2.2x the default; the minimum is darker than the default and, since T27a gave the low end a true black point, may be near black)',
    luma.min.mean < luma.default.mean && luma.default.mean < luma.max.mean && up <= 2.3 && down >= 0.0,
    `mean luma min ${f('min')}, default ${f('default')}, max ${f('max')}; max/default ${up.toFixed(2)}, min/default ${down.toFixed(2)}`);
}
// In the dark the Orderly is drawn as it is (owner, 17 Nov: "If the lights are off, don't make a
// silhouette, just don't hide it"; net/client.gd draw_in_dark, T20a). This replaces the old rule (never
// drawn while dark): on every dark frame it is not hidden (unless it has us: taken, or the catch's noise),
// and it is never drawn brighter or outlined: the same look as in the light (client/orderly_view.gd look),
// with no glow, outline pass, overlay or light added.
const dark = { frames: 0, drawn: 0, hidden: 0, changed: 0, last: null };
const lookOf = (l) => `sig ${l?.sig}, glow ${l?.glow}, unshaded ${l?.unshaded}, passes ${l?.passes}, overlays ${l?.overlays}, lights ${l?.lights}`;
const darkFrame = (s) => {
  if (!s.dark) return;
  dark.frames++;
  if (s.orderly.drawn) {
    dark.drawn++;
    const l = s.orderly.look ?? {};
    if (l.sig !== litLook.sig || l.glow !== litLook.glow || l.unshaded !== litLook.unshaded || l.passes !== litLook.passes || l.overlays !== litLook.overlays || l.lights !== litLook.lights) {
      dark.changed++;
      dark.last = l;
    }
  } else if (s.orderly.pose && !s.orderly.taken && !s.client.noise) dark.hidden++;
};
s = await until((s) => { darkFrame(s); return s.phase !== 'coming'; }, 60000, 50);
// The screen is drawn a little behind the host (interpolation) and the client keeps a blink dark one
// tick past its end (net/client.gd _is_dark), so the lights come back a moment after the phase turns:
// within 0.3 s of host time.
{
  const lit = s.dark ? await until((s) => { darkFrame(s); return !s.dark; }, 3000, 20) : s;
  const late = lit.t - s.t;
  check('in the dark the Orderly is drawn as it is: never hidden, never brighter or outlined',
    dark.drawn >= 10 && dark.hidden === 0 && dark.changed === 0 && litLook.passes === 0 && litLook.overlays === 0 && litLook.lights === 0,
    `drawn on ${dark.drawn} of ${dark.frames} dark frames, hidden on ${dark.hidden}, look changed on ${dark.changed}; lit: ${lookOf(litLook)}${dark.last ? `; dark: ${lookOf(dark.last)}` : ''}`);
  check('the lights come back as the car arrives', s.phase === 'boarding' && !lit.dark && late <= 0.3, `phase ${s.phase}, lit ${late.toFixed(2)} s of host time after it turned, caught ${s.events.caught ?? 0} times so far`);
}

// ---- 8. The dash back: out of the hide (the slow way), the Orderly watched when it is in view. If it took
// us at some point, our tape is on the floor where it happened: get it.
if (s.client.noise) s = await until((s) => !s.client.noise, 4000);
if (s.mySeek?.phase === 'inside') s = await getOut(ctx);
await watchOrderly(s);
await wait(300);

s = await state();
const floorTape = s.tapes.count === 0 ? JSON.parse(await cmd('floortapes'))[0] : null;
if (floorTape) {
  const c = { level: floorTape.at.level, x: Math.floor(floorTape.at.x / S), y: Math.floor(floorTape.at.z / S) };
  await walk(c.level, c.x, c.y, 9);
  await cmd('pick');
  s = await until((s) => s.tapes.count > 0, 2000, 50);
  check('the dropped tape picked up again', s.tapes.count > 0, `value ${s.tapes.value.toFixed(1)}`);
}
await walk(plan.landing.level, plan.landing.x, plan.landing.y, 9);
await cmd(`face ${plan.car.doorX} ${plan.car.doorZ} 1.4`);
await wait(900);
s = await state();
await shot('lights-back-car-open');
check('the car is open for boarding', s.phase === 'boarding' && s.client.doors > 0.9, `bell in ${s.bellLeft.toFixed(1)} s, doors ${s.client.doors.toFixed(2)}`);// Walk in through the doorway, then step to the left half (BANK).
await cmd(`face ${plan.car.doorX + plan.car.inX * 2} ${plan.car.doorZ + plan.car.inZ * 2}`);
await cmd('move 1 0 0 0');
s = await until((s) => s.me.aboard === true && Math.abs((s.me.x - plan.car.doorX) * plan.car.inX + (s.me.z - plan.car.doorZ) * plan.car.inZ) > 1.1, 4000, 30);
await cmd('move 0 -1 0 0');
s = await until((s) => s.me.side === 'bank', 3000, 30);
await cmd('stopmove');
check('aboard, standing on BANK: the vote', s.me.aboard && s.me.side === 'bank' && s.votes.bank === 1, `votes ${JSON.stringify(s.votes)}`);
await cmd(`look ${(Math.atan2(plan.car.inX, plan.car.inZ) * 180) / Math.PI} -55`);
await wait(500);
await shot('vote-bank');
await cmd('look ' + ((Math.atan2(plan.car.inX, plan.car.inZ) * 180) / Math.PI) + ' 0');

// ---- 8b. With the quota on, the day's quota is a lock (North Star V30): one reading does not meet it, so BANK is refused, the
// car goes DOWN and the voice says so. On the next floor the count starts again although the tape is still held. The run
// ends there: banking, the prison and day 2 are the run without a quota's.
if (quotaN) {
  const next = nextDepth(1);
  await cmd('timescale 4');
  s = await until((s) => s.depth === next && s.client.built === next && s.doorsOpen, 60000, 100);
  await cmd('timescale 1');
  const said = s.client.spoken.find((id) => id.startsWith('bank_refused_'));
  check(`the day's quota is not met: BANK is refused and said so, and the car goes down to floor ${next}`,
    s.depth === next && s.client.built === next && s.events.bankRefused === 1 && said !== undefined && s.client.goingUp !== true && s.day?.result == null,
    `depth ${s.depth}, refusals ${s.events.bankRefused ?? 0}, spoken ${said ?? 'no line'}, owed ${s.day?.quota}, result ${JSON.stringify(s.day?.result ?? null)}`);
  const held = s.tapes.value;
  const pn = JSON.parse(await cmd('plan'));
  await cmd('move 1 0 0 0');
  await until((s) => !s.me.aboard, 4000, 30);
  await wait(500);
  await cmd('stopmove');
  await refusedCall(`floor ${next}, with the tape from floor 1 (${held.toFixed(1)}) still held`, pn.landing);
  check('floor 1\'s tape is still held', held > 0, `value ${held.toFixed(1)}`);
  await finish();
}

// ---- 9. The bell; banked; the car rides UP to the prison (the game's run is a run of days: no end
// screen). The numbers on screen are the host's settled day (the snapshot's day block).
await cmd('timescale 4');
s = await until((s) => s.client.goingUp === true || s.phase === 'ended', 30000, 100);
await cmd('timescale 1');
const bankedTotal = s.summary?.total;
check('the bell, then banked: the car rides UP', s.client.goingUp === true && s.summary && !s.summary.wiped && s.day?.result != null, `total ${bankedTotal?.toFixed(1)}, phase ${s.phase}`);
await wait(2500);
s = await state();
const r0 = s.day?.result ?? {};
check('riding up: the arrow points up, the headline is the host\'s, no end screen', s.client.goingUp === true && s.client.end.length === 0 && s.client.centerNote.startsWith(`GOING UP.  BANKED ${r0.banked} OF ${r0.quota}`),
  `indicator ${s.client.indicator}, "${s.client.centerNote}"`);
await cmd(`look ${(Math.atan2(plan.car.inX, plan.car.inZ) * 180) / Math.PI + 180} 8`);
await wait(300);
await shot('riding-up');
s = await until((s) => s.depth === 0 && s.client.built === 0 && s.doorsOpen && s.client.doors > 0.9, 60000, 100);
check('home: the prison (depth 0), doors open, no resident drawn, no end screen', s.depth === 0 && s.client.built === 0 && s.client.residentDrawn === false && s.client.end.length === 0,
  `depth ${s.depth}, phase ${s.phase}, resident drawn ${s.client.residentDrawn}`);
await shot('arrived-in-the-prison');
const spoken = s.client.spoken;
check('the announcer spoke, never the same line twice running', spoken.length >= 3 && spoken.every((id, i) => i === 0 || id !== spoken[i - 1]), spoken.join(', '));

// ---- 9b. The report board in the bank room (sim/prison.gd REPORT_BOARD (7,9), on the east wall).
// Out of the car first (paths start on the floor).
await cmd('move 1 0 0 0');
await until((s) => !s.me.aboard, 4000, 30);
await wait(300);
await cmd('stopmove');
s = await walk(0, 7, 9, 6);
await cmd('face 16 19.7 1.62');
await wait(700);
s = await state();
{
  const r = s.day.result;
  const b = s.client.board;
  const has = (t) => b.includes(t);
  const mine = `${(s.client.board.find((l) => l.endsWith(`${r.shares[s.me.id]}  ${r.credits[s.me.id]}`)) ?? '')}`;
  check('the report board shows the host\'s day: owed, banked, short by, streak, misses left, the odds, share and credits',
    has(`OWED ${r.quota}  BANKED ${r.banked}`) && has(`SHORT BY ${r.short_by}`) && has(`STREAK ${r.streak}  MISSES LEFT ${r.misses_left}`)
      && b.some((l) => l.startsWith('NO ROLL') || l.startsWith('ROLL ODDS') || l.startsWith('THIRD MISS')) && mine !== '' && r.banked === Math.floor(bankedTotal)
      && JSON.stringify(s.client.reportBoard) === JSON.stringify(b),
    b.join(' / '));
}
await shot('day-board');
// Use the shop window with the share the host just settled, then approach the skills window.
s = await walk(0, 7, 11, 6);
await cmd('face 15 24.3 1.9');
s = await until((s) => s.client.prompt === 'F  SHOP', 4000);
const shopPrompt = s.client.prompt;
const wage = s.day.result.credits[s.me.id];
const opened = JSON.parse(await cmd('shop open'));
check('the shop teller opens and shows the settled personal balance', shopPrompt === 'F  SHOP'
  && opened.ok === true && opened.view.open === true && opened.view.credits === wage && opened.view.prices.length === 6,
  `"${shopPrompt}", credits ${opened.view.credits}, host ${wage}, prices ${opened.view.prices}`);
await shot('shop-teller');
await cmd('shop close');
await walk(0, 4, 11, 6);
await cmd('face 9 24.3 1.9');
s = await until((s) => s.client.prompt === 'F  OPEN SKILLS', 4000);
const otherWindow = JSON.parse(await cmd('shop open'));
const skillCard = JSON.parse(await cmd('skill f'));
// TX2: the report is on the bank room's wall and the screen no longer copies it: the wall has it whole at the window too.
check('the skill teller opens its own card with the settled balance, the report still on the wall beside the window',
  s.client.prompt === 'F  OPEN SKILLS' && otherWindow.ok === false && otherWindow.view.open === false
  && skillCard.open === true && skillCard.credits === wage
  && s.client.board.length > 0 && JSON.stringify(s.client.reportBoard) === JSON.stringify(s.client.board),
  `"${s.client.prompt}", credits ${skillCard.credits}, host ${wage}, shop open ${otherWindow.view.open}`);
await shot('skills-window');
const closedCard = JSON.parse(await cmd('skill f'));
check('F closes the skill card so the player can walk to their bunk', closedCard.open === false);

// ---- 9c. Bed: walk to your own bunk, HOLD F TO SLEEP, the count, lights out, and the morning.
const bunk = s.bed.bunk;
s = await walk(0, bunk[0], bunk[1], 6);
await cmd(`face ${bunk[0] * 2 + 1} ${bunk[1] < 8 ? bunk[1] * 2 + 0.2 : bunk[1] * 2 + 1.8} 0.5`);
s = await until((s) => String(s.client.prompt).startsWith('HOLD F TO SLEEP'), 3000, 50);
check('at your bunk: HOLD F TO SLEEP', String(s.client.prompt).startsWith('HOLD F TO SLEEP') && s.bed.atBunk === true, `bunk (${bunk}), at (${s.me.cell.x},${s.me.cell.y}), "${s.client.prompt}"`);
await cmd('use 1');
await wait(450);
s = await state();
const half = s.bed.hold;
await shot('hold-f-to-sleep');
s = await until((s) => s.bed.inBed === true, 4000, 30);
await wait(300);
s = await state();
check('held F fills the prompt; the host lies you down; the count says IN BED 1 OF 1', half > 0.15 && half < 1 && s.bed.inBed && s.day.inBed.includes(s.me.id) && s.client.count === 'IN BED 1 OF 1' && s.client.camY - s.me.y < 1.0,
  `fill ${half.toFixed(2)}, count "${s.client.count}", eye ${(s.client.camY - s.me.y).toFixed(2)} m`);
await shot('in-bed-count');
// Alone, everyone is in: lights out at once, by the host's time.
s = await until((s) => s.client.lightsOut === true, 3000, 30);
await wait(700);
s = await state();
check('lights out: the prison goes dark at the host\'s time', s.client.lightsOut === true && s.client.bigNote === 'LIGHTS OUT' && s.hostNow >= s.day.lightsOutAt && s.client.light === 0,
  `lights out at ${s.day.lightsOutAt?.toFixed(2)}, host now ${s.hostNow?.toFixed(2)}`);
await shot('lights-out');
await cmd('use 0');
s = await until((s) => s.depth === 0 && s.shop?.host?.wake > s.hostNow, 20000, 100);
const leaveAt = s.shop?.host?.wake;
check('after lights out the host wakes the player at their prison bunk before departure',
  s.depth === 0 && s.events.wokeUp === 1 && s.me.cell.x === bunk[0] && s.me.cell.y === bunk[1]
  && !s.me.aboard && leaveAt > s.hostNow,
  `depth ${s.depth}, cell ${s.me.cell.x},${s.me.cell.y}, bunk ${bunk}, host ${s.hostNow}, departure ${leaveAt}`);
s = await until((s) => s.day?.index === 2 && s.depth === MORNING && s.client.built === MORNING && s.client.fade === 0, 60000, 100);
check(`the morning: day 2, in the car at depth ${MORNING} on a new floor (${resumeOn ? 'the floor after floor 1, the deepest the crew rode away from' : 'resume_floors=0: floor 1 again'})`,
  s.day?.index === 2 && s.depth === MORNING && s.client.built === MORNING && s.me.aboard === true && s.day.result === null && s.client.fade === 0,
  `day ${s.day?.day} (index ${s.day?.index}), depth ${s.depth}, seed ${s.seed}, owed ${s.day?.quota}, "${s.client.bigNote}"`);

// ---- 10. Day 2: ride DOWN to the next floor (NEXT_FLOOR).
s = await until((s) => s.phase === 'unloading', 15000);
await wait(300);
await shot(`woke-day-2-depth-${MORNING}`);
const p2 = JSON.parse(await cmd('plan'));
await cmd('move 1 0 0 0');
s = await until((s) => !s.me.aboard, 4000, 30);
await wait(500);
await cmd('stopmove');
s = await until((s) => s.phase === 'away', 15000, 100);
await walk(p2.landing.level, p2.landing.x, p2.landing.y, 9);
await cmd('call');
s = await until((s) => s.phase === 'coming', 3000, 50);
// The wait, sped up: nobody watches the Orderly at six times the speed, and alone a catch is the wipe (see
// step 7), so a careful player waits it out in a hide it did not see them get into, and comes out when
// the car is here.
{
  const r = await hideForTheWait(ctx);
  s = r.s;
  console.log(`  day 2: waiting in hide ${r.hide?.id} (${r.hide?.kind}), got in with ${r.note}: ${s.mySeek?.phase}, status ${s.me.status}, reasons ${s.events.reason ?? 0}`);
}
await cmd('timescale 6');
s = await until((s) => s.phase !== 'coming', 120000, 100);
await cmd('timescale 1');
if (s.mySeek?.phase === 'inside') s = await getOut(ctx);
await walk(p2.landing.level, p2.landing.x, p2.landing.y, 9);
await cmd(`face ${p2.car.doorX + p2.car.inX * 2} ${p2.car.doorZ + p2.car.inZ * 2}`);
await cmd('move 1 0 0 0');
s = await until((s) => s.me.aboard === true && Math.abs((s.me.x - p2.car.doorX) * p2.car.inX + (s.me.z - p2.car.doorZ) * p2.car.inZ) > 1.1, 4000, 30);
await cmd('move 0 1 0 0');
s = await until((s) => s.me.side === 'down', 3000, 30);
await cmd('stopmove');
check('second run: standing on DOWN', s.me.side === 'down', `votes ${JSON.stringify(s.votes)}`);
await cmd(`look ${(Math.atan2(p2.car.inX, p2.car.inZ) * 180) / Math.PI} -55`);
await wait(400);
await shot('vote-down');
await cmd('timescale 4');
s = await until((s) => s.phase === 'riding', 30000, 100);
await cmd('timescale 1');
await cmd(`look ${(Math.atan2(p2.car.inX, p2.car.inZ) * 180) / Math.PI} 12`);
await wait(700);
await shot('riding-down');
s = await until((s) => s.depth === NEXT_FLOOR && s.client.built === NEXT_FLOOR && s.doorsOpen, 75000, 100);
check(`rode down to floor ${NEXT_FLOOR}: a new plan, the doors open on it`, s.depth === NEXT_FLOOR && s.client.built === NEXT_FLOOR, `indicator ${s.client.indicator}`);
const place2 = s.place; // the place this floor is (the Annex, the Playroom, or with CLINIC_ONCE=0 and resume_floors=0 the Clinic)
// SHIP-ON: the lift terminal is on in the game's rooms by default (terminal=0 turns it off): the host's terminal block
// reaches the screen on this ride (the kiosk itself stands in the car only from the first offer).
{
  const term = JSON.parse(await cmd('terminal'));
  const off = /[?&]terminal=0/.test(opts.query ?? '');
  check(off ? 'terminal=0: the lift terminal is off' : 'the lift terminal is on in this room', off ? term.on !== true : term.on === true, `on ${term.on}, offered so far: kiosk ${term.kiosk}, played ${JSON.stringify(term.played ?? null)}, phase ${term.phase}, error ${term.error ?? ''}`);
}
await wait(800);
await shot('floor-two');

// ---- 11. Geometry on this floor: the open room looking up (no floating lights), a doorway's wall seen
// edge-on (thickness), and two rooms' props by a wall, from inside and from beyond the wall.
const p3 = JSON.parse(await cmd('plan'));
const W3 = p3.width;
const H3 = p3.height;
const cell3 = (lv, x, y) => (x < 0 || y < 0 || x >= W3 || y >= H3 ? 'void' : p3.cells[lv][y * W3 + x]);
const roomOf = (lv, x, y) => p3.rooms.find((r) => r.level === lv && x >= r.x && x < r.x + r.w && y >= r.y && y < r.y + r.h)?.id ?? -1;
let open = null;
for (let y = 0; y < H3; y++) for (let x = 0; x < W3; x++) {
  if (cell3(0, x, y) !== 'room' || cell3(1, x, y) !== 'atriumOpen') continue;
  let k = 0;
  for (let dy = -1; dy <= 1; dy++) for (let dx = -1; dx <= 1; dx++) if (cell3(1, x + dx, y + dy) === 'atriumOpen') k++;
  if (!open || k > open.k) open = { x, y, k };
}
if (open) {
  await cmd(`teleport 0 ${open.x} ${open.y}`);
  await wait(200);
  await cmd('look 30 38');
  await wait(900);
  await shot('open-room-looking-up');
  await cmd('look 210 20');
  await wait(600);
  await shot('open-room-across');
}
check('an open (double-height) room to look up in', open !== null, open ? `cell (${open.x},${open.y})` : 'none on this floor');
const door = p3.doors.find((d) => d.level === 0 && ((cell3(0, d.ax, d.ay) === 'corridor' && cell3(0, d.bx, d.by) === 'room') || (cell3(0, d.bx, d.by) === 'corridor' && cell3(0, d.ax, d.ay) === 'room')));
if (door) {
  const c = cell3(0, door.ax, door.ay) === 'corridor' ? { x: door.ax, y: door.ay } : { x: door.bx, y: door.by };
  const r = c.x === door.ax && c.y === door.ay ? { x: door.bx, y: door.by } : { x: door.ax, y: door.ay };
  const into = { x: r.x - c.x, y: r.y - c.y };
  const along = { x: -into.y, y: into.x };
  await cmd(`teleport 0 ${c.x} ${c.y}`);
  await wait(200);
  await cmd(`nudge ${along.x * 0.75 - into.x * 0.1} ${along.y * 0.75 - into.y * 0.1}`);
  await wait(200);
  const mid = { x: (c.x + r.x + 1) * 0.5 * S, z: (c.y + r.y + 1) * 0.5 * S };
  await cmd(`face ${mid.x - along.x * 0.2} ${mid.z - along.y * 0.2} 1.3`);
  await wait(700);
  await shot('doorway-wall-thickness');
}
check('a doorway to see the wall edge-on', door !== undefined);
const spots = JSON.parse(await cmd('props'));
const usedRooms = new Set();
let propViews = 0;
let propSpot = null;
for (const sp of spots) {
  // OC1: the second stop may be the Annex, some of whose props stand free of any wall (no `wall`).
  if (propViews >= 2 || sp.level !== 0 || sp.tipped || usedRooms.has(sp.room) || !Array.isArray(sp.wall)) continue;
  const [wx, wy] = sp.wall;
  const beyond = { x: sp.cx + wx, y: sp.cy + wy };
  const inside = roomOf(0, sp.cx - wx, sp.cy - wy) === sp.room ? { x: sp.cx - wx, y: sp.cy - wy } : { x: sp.cx, y: sp.cy };
  if (!['corridor', 'room', 'landing'].includes(cell3(0, beyond.x, beyond.y)) || roomOf(0, beyond.x, beyond.y) === sp.room) continue;
  usedRooms.add(sp.room);
  propViews++;
  const fc = { x: sp.foot[0] + sp.foot[2] / 2, z: sp.foot[1] + sp.foot[3] / 2 };
  if (!propSpot) propSpot = { inside, fc };
  await cmd(`teleport 0 ${inside.x} ${inside.y}`);
  await wait(200);
  await cmd(`face ${fc.x} ${fc.z} 0.6`);
  await wait(700);
  await shot(`props-room-${propViews}-inside`);
  await cmd(`teleport 0 ${beyond.x} ${beyond.y}`);
  await wait(200);
  await cmd(`nudge ${wx * 0.6} ${wy * 0.6}`);
  await wait(200);
  await cmd(`face ${fc.x} ${fc.z} 0.9`);
  await wait(700);
  await shot(`props-room-${propViews}-other-side`);
}
// OC1 and RC1: the wall check is the Clinic's only (the Annex's props stand free, no `wall` in its prop spots). Day 2's
// ride down reaches the Clinic (floor 2) only with CLINIC_ONCE=0 and ?resume_floors=0, as before RC1.
if (place2 === 'clinic') check('two rooms with props by a wall, seen from both sides', propViews === 2, `${spots.length} props on this floor`);
else console.log(`  SKIP two rooms with props by a wall: floor ${NEXT_FLOOR} is the ${place2} (${spots.length} props, ${spots.filter((x) => Array.isArray(x.wall)).length} by a wall); run with CLINIC_ONCE=0 and --query=&resume_floors=0 for the Clinic's check`);

// ---- 12. The camera drops when you creep (North Star B12): the same spot and the same look, standing
// then creeping (Ctrl held, standing still), then up again. The eye is the camera as drawn above the feet.
const eyeOf = (st) => st.client.camY - st.me.y;
if (propSpot) {
  await cmd(`teleport 0 ${propSpot.inside.x} ${propSpot.inside.y}`);
  await wait(200);
  await cmd(`face ${propSpot.fc.x} ${propSpot.fc.z} 0.9`);
  await wait(600);
}
const stood = await state();
await shot('eye-standing');
await cmd('move 0 0 0 1');
await wait(700);
const crept = await state();
await shot('eye-creeping-same-spot');
await cmd('stopmove');
await wait(600);
const upAgain = await state();
const sameSpot = Math.hypot(crept.me.x - stood.me.x, crept.me.z - stood.me.z) < 1e-6 && crept.client.yaw === stood.client.yaw && crept.client.pitch === stood.client.pitch;
check('creeping drops the camera (same spot, same look)', crept.me.gait === 'creep' && eyeOf(crept) < 1.3 && Math.abs(eyeOf(stood) - 1.65) < 0.005 && sameSpot,
  `standing eye ${eyeOf(stood).toFixed(3)} m, creeping ${eyeOf(crept).toFixed(3)} m (gait ${crept.me.gait}), same spot and look ${sameSpot}`);
check('standing up raises it again', Math.abs(eyeOf(upAgain) - 1.65) < 0.005 && upAgain.me.gait !== 'creep', `eye ${eyeOf(upAgain).toFixed(3)} m`);

// ---- 13. Down (the caught status stands for it until the downed-and-healed rules): the camera near the
// floor. Playing alone that is a wipe, so it comes last. Since LS1 and CS1 the caught scene keeps the first 1.1 s
// and the wipe's scene takes the camera 1.2 s after the catch (client/main.gd CATCH_KEEP_MS), so the floor-level
// view is only a moment: it is proved from the frame record (every frame drawn while down, client/main.gd
// _eye_check, which the wipe's own camera at wipe_scene.gd CAM_Y 1.55 m never brings near the floor), read once the
// wipe's scene has started; then the scene itself.
// RC1 makes day 2's ride down end on the Playroom (floor 4). There the test hook's `down` is undone the same tick by the
// rules (sim/run.gd: while the Minder has not found a player, the party table's sync puts a "caught" player back on their
// feet), so on the Playroom the catch is the Minder's own: between counts it walks to a player it sees and grabs anyone
// out of a hide within a metre (sim/seek.gd, the T15m grab), and in a count it finds them. The player walks up to it, as
// a careless player would (a creep, at 1.14 m/s, never catches up with its 1.2 m/s round).
let downOk;
let downHow;
let grabSeek = '';
if (place2 === 'playroom') {
  let st = await state();
  const end = Date.now() + 120000;
  while (Date.now() < end && st.me.status === 'ok') {
    await cmd(`walkto ${st.orderly.level} ${Math.floor(st.orderly.x / S)} ${Math.floor(st.orderly.z / S)} 3 walk`);
    await wait(500);
    st = await state();
  }
  await cmd('stopwalk');
  downOk = st.me.status === 'caught';
  grabSeek = String(st.mySeek?.status ?? '');
  downHow = `the Minder's own catch (its mode ${st.orderly.mode}, ${Number(st.orderly.distance).toFixed(2)} m; my seek status ${st.mySeek?.status ?? '?'})`;
} else {
  downOk = JSON.parse(await cmd('down 1')).ok === true;
  downHow = 'the test hook (down 1)';
}
const wiping = await until((st) => st.me.status === 'caught' && st.lastStand?.sceneOn === true, 6000, 50);
const downEyes = JSON.parse(await cmd('eyestats')).down;
await shot('eye-down');
// Alone, the wipe's scene takes the camera before the drop finishes, so this proves only that the drop began; the full
// floor-level view and the ring are proved with two players in play_down.mjs.
// The Playroom has no drop to the floor: the Minder grabs the player and holds them (sim/seek.gd: "found", then "taken"
// at the party table), and while its rules hold the body the client draws the held view and keeps no eye record
// (client/main.gd `held`). So there the check is the grab itself; the drop is this check's on every other floor.
const PLAYROOM_CATCH = place2 === 'playroom';
if (PLAYROOM_CATCH) check('caught on the Playroom: the Minder\'s own grab holds the player, with no drop to the floor drawn, before the wipe scene',
  downOk && wiping.me.status === 'caught' && ['found', 'taken'].includes(grabSeek) && downEyes.frames === 0,
  `by ${downHow}: status ${wiping.me.status}, seek status at the grab "${grabSeek}" and at the scene "${wiping.mySeek?.status ?? ''}", ${downEyes.frames} frames down`);
else check('down: caught, and the camera began to drop before the wipe scene', downOk && wiping.me.status === 'caught' && downEyes.frames >= 1 && downEyes.min < 1.6,
  `by ${downHow}: status ${wiping.me.status}, ${downEyes.frames} frames down, lowest eye ${downEyes.min.toFixed(3)} m`);
check('then the wipe scene plays (letterbox, its camera at the landing eye height)', wiping.lastStand?.sceneOn === true && wiping.lastStand?.letterbox === true && Math.abs(eyeOf(wiping) - 1.55) < 0.15,
  `scene ${wiping.lastStand?.sceneOn}, letterbox ${wiping.lastStand?.letterbox}, camera ${eyeOf(wiping).toFixed(3)} m above the feet`);
await wait(300);
// Every frame of the whole playthrough: the camera drawn against the camera the client judged sight
// from on that frame, and on every frame an input went, the eye in that input as sent.
const eyes = JSON.parse(await cmd('eyestats'));
const span = (k) => `${eyes[k].frames} frames ${eyes[k].min.toFixed(2)}-${eyes[k].max.toFixed(2)} m`;
// On the Playroom there are no down frames to compare (the held view, above); everywhere else there must be.
check(`every frame, standing, creeping${PLAYROOM_CATCH ? '' : ' and down'}: the eye sent to the rules is the camera drawn`, eyes.mismatch === 0 && eyes.sentMismatch === 0 && eyes.stand.frames > 100 && eyes.creep.frames > 20 && (PLAYROOM_CATCH || eyes.down.frames > 5) && eyes.sent > 50,
  `${eyes.mismatch} frames off (largest gap ${eyes.maxDiff.toFixed(4)} m), ${eyes.sentMismatch} of ${eyes.sent} inputs off (largest ${eyes.maxSentDiff.toFixed(4)} m); standing ${span('stand')}, creeping ${span('creep')}, down ${span('down')}`);
check('creeping frames go below 1.3 m', eyes.creep.min < 1.3, `lowest creeping eye ${eyes.creep.min.toFixed(2)} m`);

await finish();

async function finish() {
  const stats = JSON.parse(await cmd('stats'));
  const errors = driver.consoleLines.filter((l) => /error|pageerror/i.test(l));
  writeFileSync(join(shots, opts.report ?? 'playthrough.json'), JSON.stringify({ firstFrameMs: opts.firstFrameMs, results, sound: soundLog, stats, errors, console: driver.consoleLines.slice(-60) }, null, 2));
  const failed = results.filter((r) => !r.ok).length;
  console.log(`${results.length - failed}/${results.length} passed; console errors ${errors.length}`);
  for (const e of errors.slice(0, 10)) console.log('  ', e);
  await driver.close();
  process.exit(failed ? 1 : 0);
}
}
