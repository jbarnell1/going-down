// AX1: does the Annex's required job, the two signatures (sim/dangers/signatures.gd), over the test channel as one player
// alone would: stamps the form at the first desk, walks to the blotter and wets the strip again, stands at the second desk
// until it is warm and stamps. It knows only what the screen is sent (`dangers`) and presses F only on the prompt the screen
// shows (`lock look`). The resident is kept at the far end of the floor meanwhile (`residentto`): this is a check of the job.
//   doSignatures(cmd, wait, { plan, log, at, now, turn, pace, straight, arrows, gaze, along }) -> { ok, why, wets, prompts, seconds, arrows, warm }
// `warm`: what the screen was sent for the second desk's warming (s).
// `straight`: to the second desk first, cold as it is, as somebody does who has not thought about it.
// `arrows`: from place to place by the former crew's arrows (sim/former_marks.gd), one after the other; it stops for a moment and
// looks (`gaze`) at each. `along`: turns the look the way it walks.
// `at(stage, record)` is called at each step (one, signed, blotter, wet, two, warm, done); `now` and `turn` are a film's own
// clock and slow look (tools/film.mjs); `pace` how fast it walks (m/s).
import { spotOf } from './bed_job.mjs';

const CELL = 2, STAMP = [0.12, 0.84, 0.36], BLOT = [0, 1.02, 0.22], DESK = [0, 0, 1.17], STAND = [0, 0, 0.95];
const SIGNED = 0, DRY_AT = 1;
const FORM = ['tray', 'carried', 'lying', 'filed'], TWO = ['cold', 'warming', 'warm'];

export async function doSignatures(cmd, wait, { plan, log = () => {}, at = async () => {}, now = Date.now, turn = null, pace = 6, straight = false, arrows = false, gaze = null, along = null }) {
  const json = async (c) => JSON.parse(await cmd(c));
  const prompts = new Set();
  const t0 = now();
  let wets = 0, metArrows = 0, warm = null;
  const parts = async () => {
    const rs = (await json('dangers')).filter((r) => r.kind === 'signatures');
    return { one: rs.find((r) => r.state === 'one'), two: rs.find((r) => TWO.includes(r.state)), blot: rs.find((r) => r.state === 'blotter'), form: rs.find((r) => FORM.includes(r.state)) };
  };
  const answer = (ok, why) => ({ ok, why, wets, prompts: [...prompts], arrows: metArrows, warm, seconds: Math.round((now() - t0) / 1000) });
  const park = async (r) => {
    let best = null, far = -1;
    for (let y = 0; y < plan.height; y++) for (let x = 0; x < plan.width; x++) {
      if (plan.liftDist[y * plan.width + x] < 0 || plan.cells[0][y * plan.width + x] === 'void' || plan.cells[0][y * plan.width + x] === 'wall') continue;
      const d = Math.hypot((x + 0.5) * CELL - r.x, (y + 0.5) * CELL - r.z);
      if (d > far) { far = d; best = [x, y]; }
    }
    if (best) await cmd(`residentto 0 ${(best[0] + 0.5) * CELL} ${(best[1] + 0.5) * CELL}`);
  };
  // The look goes along with the walk, as a player's does.
  let was = null;
  const step = async () => {
    await wait(84);
    const q = await json('state');
    if (along && was && Math.hypot(q.me.x - was.x, q.me.z - was.z) > 0.05) await along(q.me.x - was.x, q.me.z - was.z);
    was = q.me;
    return q;
  };
  // By the arrows of way `nth` (0 lift to desk 1, 1 desk 1 to 2, 3 desk 2 to the blotter), in the order they are met.
  const byArrows = async (r, nth) => {
    const mine = ((await parts()).one.arrows ?? []).map((a) => [a[5].find((w) => w[0] === nth)?.[1], a]).filter((m) => m[0] !== undefined).sort((p, q) => p[0] - q[0]);
    log(`way ${nth}: ${JSON.stringify(mine.map((m) => m[1].slice(0, 5)))}`);
    for (const [, a] of mine) {
      const x = (a[1] + 0.5) * CELL, z = (a[2] + 0.5) * CELL, y = a[0] * 3.2, end = now() + 60000;
      await cmd(`walkto ${a[0]} ${a[1]} ${a[2]} ${pace}`);
      let q;
      do {
        await park(r);
        q = await step();
        if (q.auto === 'interrupted') { await wait(2000); await cmd(`walkto ${a[0]} ${a[1]} ${a[2]} ${pace}`); }
      } while (now() < end && q.auto !== 'idle' && q.auto !== 'done' && (q.me.level !== a[0] || Math.hypot(q.me.x - x, q.me.z - z) > 2.8));
      await cmd('stopwalk');
      metArrows++;
      await at('arrow', { n: [metArrows], x, y, z, level: a[0], signs: a[4] });
      if (gaze) await gaze({ x, y, z });
    }
  };
  const goTo = async (r, from, look, way = -1) => {
    if (arrows && way >= 0) await byArrows(r, way);
    const p = spotOf(r, from), l = spotOf(r, look);
    await park(r);
    const end = now() + 90000;
    let s;
    // A red badge door puts the walker back a step: again, a little later.
    for (let k = 0; k < 12; k++) {
      await cmd(`walkto ${r.level} ${Math.floor(p.x / CELL)} ${Math.floor(p.z / CELL)} ${pace}`);
      do { await park(r); s = await step(); } while (s.auto === 'walking' && now() < end);
      if (s.auto !== 'interrupted' || now() >= end) break;
      log('put back on the way');
      await wait(2000);
    }
    log(`walk to ${r.state}: ${s.auto}, ${Math.hypot(s.me.x - p.x, s.me.z - p.z).toFixed(1)} m short, at ${s.me.x.toFixed(1)} ${s.me.z.toFixed(1)} level ${s.me.level}`);
    await cmd('stopwalk');
    await cmd(`standme ${p.x} ${p.z} ${r.level}`);
    await wait(100);   // the state read next is of the new place
    if (turn) await turn(l);
    else await cmd(`face ${l.x} ${l.z} ${l.y}`);
    await wait(200);
  };
  const until = async (pred, ms) => { const end = now() + ms; let v = await parts(); while (!pred(v) && now() < end) { await wait(60); v = await parts(); } return v; };
  const hold = async (pred) => {
    await cmd('use 1');
    const a = await json('lock');
    if (!a.ok) { await cmd('use -'); return false; }
    prompts.add(a.prompt);
    const v = await until(pred, 4000);
    await cmd('use -');
    return pred(v);
  };

  let v = await parts();
  if (!v.one || !v.two || !v.blot || !v.form) return answer(false, 'no two signatures on this floor');
  warm = v.two.n[0];
  await goTo(v.one, DESK, STAMP, 0);
  await at('one', v.one);
  if (!(await hold((q) => q.form.n[SIGNED] === 1))) return answer(false, `no first stamp (${JSON.stringify(await json('lock look'))})`);
  await at('signed', v.one);
  log('stamped at the first desk');
  if (straight) {
    v = await parts();
    await goTo(v.two, DESK, STAMP, 1);
    await at('cold', v.two);
    prompts.add((await json('lock look')).prompt);
  }
  for (let tries = 0; tries < 3; tries++) {
    v = await parts();
    const was = v.form.n[DRY_AT];
    await goTo(v.blot, STAND, BLOT, straight ? 3 : 2);
    await at('blotter', v.blot);
    if (!(await hold((q) => q.form.n[DRY_AT] > was))) return answer(false, `the blotter did not wet it (${JSON.stringify([await json('lock look'), await json('state'), await parts()])})`);
    wets++;
    await at('wet', v.blot);
    await goTo(v.two, DESK, STAMP);
    await at('two', v.two);
    v = await until((q) => q.two.state === 'warm', 30000);
    await wait(120);   // the prompt under the crosshair is the next frame's
    if (v.two.state !== 'warm') return answer(false, `the second desk is ${v.two.state}`);
    await at('warm', v.two);
    if (await hold((q) => q.form.state === 'filed')) {
      await at('done', v.two);
      return answer(true, 'stamped twice');
    }
    log('dry again');
  }
  return answer(false, 'the strip dried three times');
}
