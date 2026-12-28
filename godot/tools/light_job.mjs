// BL1: does the Reactor's required job, borrowed light (sim/dangers/borrowed_light.gd), over the test channel as one player alone
// would: into the hall, to the fuse while the lights hold, takes it at the cut, sends the light on at the levers until the
// panel has it, and puts the fuse in. It knows only what the screen is sent (`late`, `dangers`) and holds F only on the prompt
// the screen shows. The four are there and hunt as they always do: it runs from one that runs, and creeps past one that looks about.
//   doBorrowedLight(cmd, wait, { plan, log, at, now, turn, pace, steps, only }) -> { ok, why, sent, prompts, seconds, downs }
// `steps`: at every lever on the way, one section at a time; else only at the last. `only`: stop once the first lever is worked.
// `ahead`: a crewmate at the lever between C and B who waits there for the cut, sends the light ahead and watches from the lever.
// `left`: the light goes to A before this player has moved (as by a friend's hand), who crosses what is dark to it.
// `at(stage, record)` is called at each step (hall, fuse, cut, taken, lever, sent, panel, done); `now` and `turn` are a film's
// own clock and slow look (tools/film.mjs); `pace` how fast it walks (m/s).
const CELL = 2, LEVER = [0, 1.02, 0.6], FACE = 0.07, LETTERS = ['A', 'B', 'C'];

/** A point in a record's own frame, in the world. */
const spotOf = (r, p) => ({ x: r.x + p[0] * Math.cos(r.yaw) + p[2] * Math.sin(r.yaw), y: p[1], z: r.z - p[0] * Math.sin(r.yaw) + p[2] * Math.cos(r.yaw) });

export async function doBorrowedLight(cmd, wait, { plan, log = () => {}, at = async () => {}, now = Date.now, turn = null, pace = 3, steps = true, only = false, left = false, along = null, gaze = null, tour = false, ahead = false }) {
  const json = async (c) => JSON.parse(await cmd(c));
  const prompts = new Set(), sent = [];
  const t0 = now();
  let downs = 0;
  const answer = (ok, why) => ({ ok, why, sent, prompts: [...prompts], downs, seconds: Math.round((now() - t0) / 1000) });
  const levers = async () => (await json('dangers')).filter((r) => r.kind === 'borrowed_light').sort((a, b) => a.n[0] - b.n[0]);
  const lit = (ls) => 'abc'.indexOf([...ls].sort((a, b) => b.since - a.since)[0].state);
  const late = () => json('late');
  const me = async () => (await json('state')).me;
  const near = (l, m) => Math.min(Infinity, ...(l.reactor?.crew ?? []).filter((b) => b[5] === 'zombie_run').map((b) => Math.hypot(b[0] - m.x, b[2] - m.z)));
  // As a careful player: from one that runs it runs, past one that only looks about it creeps, else it walks.
  const about = (l, m) => Math.min(Infinity, ...(l.reactor?.crew ?? []).filter((b) => b[5] !== 'still' && b[5] !== 'zombie_run').map((b) => Math.hypot(b[0] - m.x, b[2] - m.z)));
  const go = async (p, close, ms = 60000) => {
    const end = now() + ms;
    let gait = '', m = await me();
    while (now() < end) {
      const l = await late();
      m = await me();
      if (m.status !== 'ok') { downs++; return false; }
      if (Math.hypot(m.x - p.x, m.z - p.z) < close) break;
      const want = near(l, m) < 9 ? 'sprint' : l.reactor?.power === 1 && about(l, m) < 9 && !ahead ? 'creep' : 'walk';
      const q = await json('state');
      if (want !== gait || q.auto !== 'walking') { await cmd(`walkto 0 ${Math.floor(p.x / CELL)} ${Math.floor(p.z / CELL)} ${{ sprint: 5, creep: 1.5, walk: pace }[want]} ${want}`); gait = want; }
      const was = m;
      if (along) for (let i = 0; i < 2; i++) { await wait(42); m = await me(); if (Math.hypot(m.x - was.x, m.z - was.z) > 0.05) await along(m.x - was.x, m.z - was.z, ahead ? 0 : -4); }
      else await wait(84);
      if ((await json('state')).auto === 'done') break;
    }
    await cmd('stopwalk');
    return true;
  };
  const look = async (l) => { if (turn) await turn(l); else await cmd(`face ${l.x} ${l.z} ${l.y}`); await wait(120); };
  const until = async (f, ms) => { const end = now() + ms; let v = await f(); while (!v && now() < end) { await wait(60); v = await f(); } return v; };

  let ls = await levers();
  if (ls.length !== 2) return answer(false, `no levers on this floor (${ls.length})`);
  const ls0 = ls;
  let l = await late();
  const fuse = { x: l.reactor.fuseAt[0], y: 0.2, z: l.reactor.fuseAt[2] }, cab = { x: l.station.cabinet.at[0], y: 1.05, z: l.station.cabinet.at[2] };
  await until(async () => (await me()).z < l.station.lift_door[2] - 0.6, 3000);
  if (ahead) {
    // A crewmate's part: while the lights hold to the lever between C and B, on its far side, and wait there; at the cut the light
    // goes ahead to B, and from the lever this player watches the one of the four that lies there.
    const r = ls[1], hand = spotOf(r, LEVER), stand = spotOf(r, [0, 0, 1 - FACE]), hall = { x: stand.x, y: 1.5, z: r.z + 10 };
    // It waits nearer the lift and walks up the hall so as to be there some two seconds before the cut.
    const from = { x: stand.x, z: r.z + 16 };
    // The lights begin to hold once somebody is well in the hall (-1 until then).
    if (!(await go({ x: stand.x, z: r.z + 6 }, 0.5)) || !(await go(from, 0.5))) return answer(false, 'caught before the cut');
    await look({ ...hand, y: 1.5 });
    await until(async () => { const l2 = await late(); return l2.reactor.power === 1 || l2.reactor.holdLeft >= 0 && l2.reactor.holdLeft < 17 / pace + 2.4; }, 60000);
    log(`walks t ${(now() / 1000).toFixed(1)} from ${r.z + 16}`);
    if (!(await go({ x: stand.x, z: stand.z - 1 }, 0.15))) return answer(false, 'caught before the cut');
    log(`at the lever t ${(now() / 1000).toFixed(1)}`);
    await look(hall);
    if (!(await until(async () => (await late()).reactor.power === 1, 60000))) return answer(false, 'the power never went');
    // One patch of the floor beyond the lever, where those of the four lie that are nearest: the same before the pull and after it.
    const lying = ((await late()).reactor?.crew ?? []).filter((b) => b[2] > r.z && Math.hypot(b[0] - stand.x, b[2] - stand.z) < 9).sort((a, b) => a[2] - b[2]).slice(0, 2);
    const patch = lying.length ? { x: lying.reduce((a, b) => a + b[0], 0) / lying.length, y: 0.7, z: lying.reduce((a, b) => a + b[2], 0) / lying.length } : hall;
    await at('cut', r);
    await look(patch);
    await wait(450);   // a moment to see what is dark
    await look(hand);
    await cmd('use 1');
    const went = await until(async () => { prompts.add((await json('lock')).prompt); return lit(await levers()) === 1; }, 3000);
    await cmd('use -');
    if (!went) return answer(false, `the lever did nothing (${JSON.stringify(await json('lock'))}, ${JSON.stringify(await me())})`);
    sent.push('B');
    await at('relay', r);
    const t1 = now(), seen = (l2, m2) => log(`relay +${((now() - t1) / 1000).toFixed(1)} s ${m2.status} ${m2.z.toFixed(1)} ${(l2.reactor?.crew ?? []).map((b) => `${b[5]} ${Math.hypot(b[0] - m2.x, b[2] - m2.z).toFixed(1)}${b[2] > r.z ? ' B' : ''}`).join(', ')}`);
    await look(patch);
    let ran = false;
    while (now() - t1 < 6500) {
      const l2 = await late(), m2 = await me();
      seen(l2, m2);
      if (m2.status !== 'ok') return answer(false, 'caught after the relay');
      // One of them is nearly on its feet: back into the dark, the eyes on the light they come through.
      if (now() - t1 >= 1900) {
        // By the movement keys, for a walk to a place turns the head with it.
        const d = { x: patch.x - m2.x, z: patch.z - m2.z }, n = Math.hypot(d.x, d.z) || 1;
        if (!ran) log('steps back');
        ran = true;
        await cmd(`move ${(-d.z / n).toFixed(2)} ${(-d.x / n).toFixed(2)} 0 0`);
        await cmd(`look ${(Math.atan2(-d.x, -d.z) * 180 / Math.PI).toFixed(2)} ${(Math.atan2(patch.y - 1.65, n) * 180 / Math.PI).toFixed(2)}`);
        await wait(42);
        continue;
      }
      await wait(84);
    }
    await cmd('stopmove');
    return answer(true, 'the light is sent ahead');
  }
  if (!(await go(fuse, 1.4))) return answer(false, 'caught on the way to the fuse');
  await at('fuse', fuse);
  await look(fuse);
  if (!(await until(async () => (await late()).reactor.power === 1, 60000))) return answer(false, 'the power never went');
  await at('cut', fuse);
  await cmd('use 1');
  const took = await until(async () => { const x = await late(); prompts.add(x.prompt); return x.reactor.holder === x.me; }, 3000);
  await cmd('use -');
  if (!took) return answer(false, `the fuse was not taken ("${(await late()).prompt}")`);
  await at('taken', fuse);
  if (left) {
    // A friend by the lift has the light sent to the panel: this player is still in the section behind.
    ls = await levers();
    await cmd(`dangerstate ${ls[0].id} a`);
    sent.push('A by a friend');
    await at('sent', ls[0]);
  }
  if (tour && gaze) {
    // For stills: each section with the light, from the hall's far end and from the lift's, one after the other.
    for (const z of [ls0[1].z - 5, ls0[0].z + 3]) {
      const mid = { x: spotOf(ls0[0], [0, 0, 3]).x, z };
      if (!(await go(mid, 0.7, 25000))) return answer(false, 'caught');
      for (const q of 'abc') {
        await cmd(`dangerstate ${ls0[0].id} ${q}`);
        await gaze({ x: mid.x, y: 1.5, z: z + (z < ls0[1].z ? 12 : -12) });
        await at(`view_${q}`, ls0[0]);
      }
    }
    return answer(true, 'seen');
  }
  for (let k = 0; k < 6; k++) {
    ls = await levers();
    const where = lit(ls);
    if (where <= 0) break;
    const m = await me();
    // The nearest lever on the way to the lift, from its far side; it sends the light past itself, or on from there.
    const line = steps && where === 2 && m.z < ls[1].z ? 1 : 0;
    const r = ls[line];
    const stand = { ...spotOf(r, [0, 0, 1 - FACE]) };
    stand.z -= 1;
    if (gaze && m.z < r.z - 8) {
      // A film: the sign over the lever as it reads from eight metres.
      if (!(await go({ x: stand.x, z: r.z - 8 }, 0.7, 20000))) return answer(false, 'caught on the way to a lever');
      await gaze(spotOf(r, [0, 2.3, 0.1]));
      await at('sign', r);
    }
    if (!(await go(stand, 0.7))) return answer(false, 'caught on the way to a lever');
    await cmd(`standme ${stand.x} ${stand.z} 0`);
    await look(spotOf(r, LEVER));
    await at('lever', r);
    await cmd('use 1');
    const a = await json('lock');
    prompts.add(a.prompt);
    const moved = a.ok && await until(async () => lit(await levers()) !== where, 3500);
    await cmd('use -');
    if (!moved) return answer(false, `the lever did nothing (${JSON.stringify(a)}, ${JSON.stringify(await me())})`);
    sent.push(LETTERS[lit(await levers())]);
    log(`lever ${line}: light in ${sent.at(-1)}`);
    // And along the hall, where the lamps come up.
    if (gaze && near(await late(), await me()) > 11) { const p = spotOf(r, [0, 2.2, 1.6]); await gaze({ ...p, z: p.z + (LETTERS.indexOf(sent.at(-1)) <= line ? 12 : -12) }); }
    if (only || near(await late(), await me()) > 11) await at('sent', r);
    if (only) return answer(true, 'one lever');
  }
  if (!(await go(cab, 1.5))) return answer(false, 'caught on the way to the panel');
  await look(cab);
  prompts.add((await late()).prompt);
  await at('panel', cab);
  await cmd('use 1');
  const back = await until(async () => (await late()).reactor.power === 2, 3000);
  await cmd('use -');
  if (!back) return answer(false, `the panel took no fuse ("${(await late()).prompt}")`);
  await at('done', cab);
  return answer(true, 'the power is back');
}
