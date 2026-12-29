// MP1: does the Playroom's required job, the missing piece (sim/dangers/track_gap.gd), over the test channel as one player
// alone would: sends a ball down the track with the gap, listens where it comes out, goes there, takes the piece out of the
// tray, fits it and sends another ball. It knows only what the screen is sent (`dangers`) and presses F only on the
// prompt the screen shows (`lock look`). The Minder is kept at the far end of the floor meanwhile (`residentto`): this is a
// check of the job.
//   doPiece(cmd, wait, { plan, log, at, now, turn, along, pace, balls, count }) -> { ok, why, balls, prompts, seconds, counts, through }
// Whenever a count begins it goes into the nearest hide, stays there until the count is over (the Minder searches as ever) and
// goes on. `count`: it brings one on itself, by a sprint on the way to the flap; 'taken': on the way back, with the piece in hand.
// `at(stage, record)` is called at each step (track, ball, fell, flap, elbow, taken, fitted, last, done); `now`, `turn` and
// `along` are a film's own clock, slow look and look along the way (tools/film.mjs); `pace` how fast it walks (m/s).
import { spotOf } from './bed_job.mjs';

const CELL = 2, LEVER = [0.66, 1.10, 0.30], WHEEL = [-0.32, 0.93, 0.30], TRAY = [0, 0.92, 0.17];
const GAP = ['open', 'run', 'fitted', 'last', 'whole'], FLAP = ['still', 'swing'], ELBOW = ['home', 'carried', 'lying', 'set'];
const FALLS = 2000, ARRIVES = 6000;

export async function doPiece(cmd, wait, { plan, log = () => {}, at = async () => {}, now = Date.now, turn = null, along = null, pace = 6, balls = 1, count = false }) {
  const json = async (c) => JSON.parse(await cmd(c));
  const prompts = new Set();
  const t0 = now();
  let sent = 0, counts = 0, sprint = false, taken = false;
  const through = [];   // what the piece was before each hide and after it: it goes in with whoever carries it
  const parts = async () => {
    const rs = (await json('dangers')).filter((r) => r.kind === 'track_gap');
    return { gap: rs.find((r) => GAP.includes(r.state)), flap: rs.find((r) => FLAP.includes(r.state)), elbow: rs.find((r) => ELBOW.includes(r.state)) };
  };
  const answer = (ok, why) => ({ ok, why, balls: sent, counts, through, prompts: [...prompts], seconds: Math.round((now() - t0) / 1000) });
  const park = async (r) => {
    let best = null, far = -1;
    for (let y = 0; y < plan.height; y++) for (let x = 0; x < plan.width; x++) {
      if (plan.liftDist[y * plan.width + x] < 0 || plan.cells[0][y * plan.width + x] === 'void' || plan.cells[0][y * plan.width + x] === 'wall') continue;
      const d = Math.hypot((x + 0.5) * CELL - r.x, (y + 0.5) * CELL - r.z);
      if (d > far) { far = d; best = [x, y]; }
    }
    if (best) await cmd(`residentto 0 ${(best[0] + 0.5) * CELL} ${(best[1] + 0.5) * CELL}`);
  };
  let was = null;
  const step = async () => {
    await wait(84);
    const q = await json('state');
    if (along && was && Math.hypot(q.me.x - was.x, q.me.z - was.z) > 0.05) await along(q.me.x - was.x, q.me.z - was.z);
    was = q.me;
    return q;
  };
  // The nearest hide on this storey, inside until nobody searches any more.
  const counting = (q) => ['hide', 'seek'].includes(q.hide?.phase);
  const cover = async () => {
    counts++;
    sprint = false;
    let q = await json('state');
    const near = (await json('hides')).filter((h) => h.level === q.me.level).sort((a, b) => Math.hypot(a.front[0] - q.me.x, a.front[1] - q.me.z) - Math.hypot(b.front[0] - q.me.x, b.front[1] - q.me.z));
    await at('count', {});
    for (const h of near.slice(0, 4)) {
      await cmd(`walkto ${h.level} ${Math.floor(h.front[0] / CELL)} ${Math.floor(h.front[1] / CELL)} 5 walk`);
      do q = await step(); while (q.auto === 'walking');
      await cmd('stopwalk');
      await cmd(`standme ${h.front[0]} ${h.front[1]} ${h.level}`);
      await wait(150);
      await cmd('hide');
      const end = now() + 3000;
      do { await wait(84); q = await json('state'); } while (q.mySeek?.phase !== 'inside' && now() < end);
      log(`a count: ${h.kind}, ${q.mySeek?.phase}`);
      if (q.mySeek?.phase === 'inside') break;
    }
    await at('hidden', {});
    do { await wait(250); q = await json('state'); } while (counting(q));
    await at('over', {});
    await cmd('hide');
    const end = now() + 4000;
    do { await wait(84); q = await json('state'); } while (q.mySeek?.phase !== 'out' && now() < end);
  };
  const look = async (r, to) => {
    const l = spotOf(r, to);
    if (turn) await turn(l);
    else await cmd(`face ${l.x} ${l.z} ${l.y}`);
    await wait(200);
  };
  const goTo = async (r, from, to) => {
    const p = spotOf(r, from);
    let end = now() + 120000, steps = 0;
    await park(r);
    let s;
    for (let k = 0; k < 12; k++) {
      await cmd(`walkto ${r.level} ${Math.floor(p.x / CELL)} ${Math.floor(p.z / CELL)} ${sprint ? '5 sprint' : pace}`);
      do { await park(r); s = await step(); steps++; } while (s.auto === 'walking' && now() < end && !counting(s) && !(count && !sprint && (count === 'taken' ? taken && !through.includes('carried carried') : !counts && sent) && steps > (count === 'taken' ? 15 : 50)));
      if (counting(s)) {
        const t = now();
        await cmd('stopwalk');
        const had = (await parts()).elbow?.state;
        await cover();
        const after = (await parts()).elbow?.state;
        log(`the piece before the hide ${had}, after it ${after}`);
        through.push(`${had} ${after}`);
        end += now() - t;
        continue;
      }
      if (s.auto === 'walking' && now() < end) { sprint = true; continue; }
      if (s.auto !== 'interrupted' || now() >= end) break;
      log('put back on the way');
      await wait(2000);
    }
    log(`walk to ${r.state}: ${s.auto}, ${Math.hypot(s.me.x - p.x, s.me.z - p.z).toFixed(1)} m short, at ${s.me.x.toFixed(1)} ${s.me.z.toFixed(1)} level ${s.me.level}`);
    await cmd('stopwalk');
    await cmd(`standme ${p.x} ${p.z} ${r.level}`);
    await wait(100);
    await look(r, to);
  };
  const until = async (pred, ms) => { const end = now() + ms; let v = await parts(); while (!pred(v) && now() < end) { await wait(60); v = await parts(); } return v; };
  const hold = async (pred, ms = 5000) => {
    await cmd('use 1');
    const a = await json('lock');
    if (!a.ok) { await cmd('use -'); return false; }
    prompts.add(a.prompt);
    const v = await until(pred, ms);
    await cmd('use -');
    return pred(v);
  };
  const before = (thing) => [thing[0], 0, 1.1];

  let v = await parts();
  if (!v.gap || !v.flap || !v.elbow) return answer(false, 'no missing piece on this floor');
  await goTo(v.gap, [0.1, 0, 1.5], [0, 1.1, 0.3]);
  await at('track', v.gap);
  for (let k = 0; k < balls; k++) {
    await goTo(v.gap, before(LEVER), LEVER);
    if (!(await hold((q) => q.gap.state === 'run'))) return answer(false, `no ball (${JSON.stringify(await json('lock look'))})`);
    sent++;
    await at('ball', v.gap);
    await look(v.gap, WHEEL);
    await wait(FALLS);
    await at('fell', v.gap);
    v = await until((q) => q.flap.state === 'swing', ARRIVES);
    if (v.flap.state !== 'swing') return answer(false, 'the ball came out nowhere');
    await at('flap', v.flap);
  }
  await goTo(v.flap, [0, 0, 1.9], [0, 1.25, 0.1]);
  await at('elbow', v.flap);
  await goTo(v.flap, before(TRAY), TRAY);
  if (!(await hold((q) => q.elbow.state === 'carried'))) return answer(false, `the piece was not taken (${JSON.stringify(await json('lock look'))})`);
  taken = true;
  await at('taken', v.flap);
  await goTo(v.gap, before(WHEEL), WHEEL);
  if (!(await hold((q) => q.gap.state === 'fitted'))) return answer(false, `it was not fitted (${JSON.stringify(await json('lock look'))})`);
  await at('fitted', v.gap);
  await goTo(v.gap, before(LEVER), LEVER);
  if (!(await hold((q) => q.gap.state === 'last'))) return answer(false, `no last ball (${JSON.stringify(await json('lock look'))})`);
  sent++;
  await at('last', v.gap);
  await look(v.gap, [0, 0.9, 0.3]);
  v = await until((q) => q.gap.state === 'whole', 9000);
  await at('done', v.gap);
  if (count === 'taken' && !through.includes('carried carried')) return answer(false, `no count came while it was carried, or it did not come out of the hide (${through})`);
  return answer(v.gap.state === 'whole', 'the ball ran through');
}
