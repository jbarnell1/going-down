// BC1: does the Clinic's required job, the bed count (sim/dangers/bed_count.gd), over the test channel as one player would:
// reads the register, draws every curtain back, reads the bands with F held, steps back when a patient stirs, and voids the
// later of the two beds with one number at its foot. It knows only what the screen is sent (`dangers`) and presses F only on
// the prompt the screen shows (`lock look`). Between things it walks (`walkto`); at a thing it is stood on the exact spot
// (`standme`). The resident is kept at the far end of the floor meanwhile (`residentto`, alone only): this is a check of
// the job, not of the resident.
//   doBedCount(cmd, wait, { plan, log, at, now, turn }) -> { ok, why, read, of, startles, prompts, seconds }
// `at(stage, record)` is called at each step (register, read, curtain, open, band, stir, swipe, chart, done); an answer of
// 'stay' to 'stir' keeps the player where they stand. `now` and `turn` are a film's own clock and slow look (tools/film.mjs).
const HALF = 0.62, DEEP = 2.16, WRIST = [0.36, 0.78, 1.12], FOOT = [0, 0.72, 2.02], BOOK = [0, 1.06, 0.26];
const CELL = 2, PLATE = 0, MARK = 1, NUMBER = 2, DAY = 3, SIDE = 5, REGISTER = ['closed', 'book', 'jam', 'done'];

/** A spot in the thing's own frame (x along the wall, y up, z out from it) in the floor's metres. */
export const spotOf = (r, [x, y, z]) => ({ x: r.x + x * Math.cos(r.yaw) + z * Math.sin(r.yaw), y: r.y + y, z: r.z - x * Math.sin(r.yaw) + z * Math.cos(r.yaw) });
export const isRegister = (r) => REGISTER.includes(r.state);

/** The bed to void by what has been read: of two bands with one number, the later day's. */
export const falseBed = (beds) => beds.find((a) => a.n[NUMBER] > 0 && beds.some((b) => b !== a && b.n[NUMBER] === a.n[NUMBER] && a.n[DAY] > b.n[DAY]));

export async function doBedCount(cmd, wait, { plan, log = () => {}, at = async () => {}, now = Date.now, turn = null }) {
  const json = async (c) => JSON.parse(await cmd(c));
  const prompts = new Set();
  const t0 = now();
  let startles = 0;
  const recs = async () => (await json('dangers')).filter((r) => r.kind === 'bed_count');
  const split = (rs) => ({ reg: rs.find(isRegister), beds: rs.filter((r) => !isRegister(r)).sort((a, b) => a.n[PLATE] - b.n[PLATE]) });
  const answer = (ok, why, beds = []) => ({ ok, why, read: beds.filter((b) => b.n[MARK] > 0).length, of: beds.length, startles, prompts: [...prompts], seconds: Math.round((now() - t0) / 1000) });
  // The far end from a thing: the walkable cell farthest from it, for the resident.
  const park = async (r) => {
    let best = null, far = -1;
    for (let y = 0; y < plan.height; y++) for (let x = 0; x < plan.width; x++) {
      if (plan.liftDist[y * plan.width + x] < 0 || plan.cells[0][y * plan.width + x] === 'void' || plan.cells[0][y * plan.width + x] === 'wall') continue;
      const d = Math.hypot((x + 0.5) * CELL - r.x, (y + 0.5) * CELL - r.z);
      if (d > far) { far = d; best = [x, y]; }
    }
    if (best) await cmd(`residentto 0 ${(best[0] + 0.5) * CELL} ${(best[1] + 0.5) * CELL}`);
  };
  const goTo = async (r, from, look) => {
    const p = spotOf(r, from), l = spotOf(r, look);
    await park(r);
    let s = await json('state');
    if (Math.hypot(s.me.x - p.x, s.me.z - p.z) > 3 || s.me.cell.level !== r.level) {
      await cmd(`walkto ${r.level} ${Math.floor(p.x / CELL)} ${Math.floor(p.z / CELL)} 6`);
      const end = now() + 60000;
      do { await wait(250); await park(r); s = await json('state'); } while (s.auto === 'walking' && now() < end);
      await cmd('stopwalk');
    }
    await cmd(`standme ${p.x} ${p.z} ${r.level}`);
    await wait(250);
    if (turn) await turn(l);
    else await cmd(`face ${l.x} ${l.z} ${l.y}`);
    await wait(250);
  };
  const press = async () => { const a = await json('lock'); prompts.add(a.prompt); return a.ok; };
  const until = async (pred, ms) => { const end = now() + ms; let v = split(await recs()); while (!pred(v) && now() < end) { await wait(60); v = split(await recs()); } return v; };

  let { reg, beds } = split(await recs());
  if (!reg || beds.length === 0) return answer(false, 'no bed count on this floor');
  await goTo(reg, [0, 0, 1.0], BOOK);
  await at('register', reg);
  if (!(await press())) return answer(false, `no prompt at the register (${JSON.stringify(await json('lock look'))})`);
  ({ reg, beds } = await until((v) => v.reg.state === 'book', 3000));
  if (reg.state !== 'book') return answer(false, 'the register was not read');
  await at('read', reg);
  for (const plate of beds.map((b) => b.n[PLATE])) {
    if (falseBed(beds)) break;
    const bed = () => beds.find((b) => b.n[PLATE] === plate);
    const beside = [(HALF + 0.42) * bed().n[SIDE], 0, WRIST[2]], wrist = [WRIST[0] * bed().n[SIDE], WRIST[1], WRIST[2]];
    await goTo(bed(), beside, wrist);
    await at('curtain', bed());
    if (!(await press())) return answer(false, `no prompt at bed ${plate}'s curtain (${JSON.stringify(await json('lock look'))})`, beds);
    ({ reg, beds } = await until((v) => v.beds.find((b) => b.n[PLATE] === plate).state !== 'drawn', 3000));
    if (bed().state === 'drawn') return answer(false, `bed ${plate}'s curtain did not open`, beds);
    await wait(300);
    await at('open', bed());
    for (let tries = 0; tries < 3 && bed().n[MARK] === 0; tries++) {
      await cmd('use 1');
      if (!(await press())) { await cmd('use -'); return answer(false, `no prompt at bed ${plate}'s band (${JSON.stringify(await json('lock look'))})`, beds); }
      ({ reg, beds } = await until((v) => { const b = v.beds.find((q) => q.n[PLATE] === plate); return b.n[MARK] > 0 || b.state === 'stir'; }, 4000));
      await cmd('use -');
      if (bed().state === 'stir') {
        // The warning: a step back past the foot, out of the arm's reach; when it has sunk back the band is read.
        startles++;
        log(`bed ${plate} stirs`);
        if ((await at('stir', bed())) !== 'stay') {
          const back = spotOf(bed(), [0.95 * bed().n[SIDE], 0, DEEP + 0.8]);
          await cmd(`standme ${back.x} ${back.z} ${bed().level}`);
        }
        ({ reg, beds } = await until((v) => v.beds.find((q) => q.n[PLATE] === plate).state !== 'stir', 4000));
        await at('swipe', bed());
        ({ reg, beds } = await until((v) => v.beds.find((q) => q.n[PLATE] === plate).state === 'sunk', 6000));
        await goTo(bed(), beside, wrist);
      }
    }
    if (bed().n[MARK] === 0) return answer(false, `bed ${plate}'s band was not read`, beds);
    await at('band', bed());
    log(`bed ${plate} read: no ${bed().n[NUMBER]}, day ${bed().n[DAY]}`);
  }
  const wrong = falseBed(beds);
  if (!wrong) return answer(false, 'no two bands with one number', beds);
  await goTo(wrong, [0, 0, DEEP + 0.6], FOOT);
  await at('chart', wrong);
  await cmd('use 1');
  if (!(await press())) { await cmd('use -'); return answer(false, `no prompt at the foot of bed ${wrong.n[PLATE]} (${JSON.stringify(await json('lock look'))})`, beds); }
  ({ reg, beds } = await until((v) => v.reg.state === 'done' || v.reg.state === 'jam', 5000));
  await cmd('use -');
  await at('done', beds.find((b) => b.id === wrong.id));
  return answer(reg.state === 'done', reg.state === 'done' ? `bed ${wrong.n[PLATE]} voided` : `the register is ${reg.state}`, beds);
}
