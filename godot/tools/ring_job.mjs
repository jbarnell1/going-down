// RT1: does the Arboretum's required job, the ring test (sim/dangers/trunk_tags.gd), over the test channel as one player alone would:
// by the old crew's paint to each tagged trunk, a strike, off the place while the Groundskeeper may come, back to read the gauge, and the
// tag on the trunk whose pointer stands in the marked part. It knows only what the screen is sent (`dangers`: n = [number, swing or -1], and
// the marks), and presses F only on the prompt the screen shows (`lock look`). He is awake, unless `parked`.
//   doRingTest(cmd, wait, { plan, log, at, now, turn, gaze, along, pace, until, parked, stays }) -> { ok, why, struck, came, prompts, seconds }
// `at(stage, record)` is called at each step (mark, tag, struck, aside, back, read, hung); `now`, `turn`, `gaze` and `along` are a film's own clock
// and looks (tools/film.mjs). `until`: stop once so many trunks are read. `parked`: he is kept far off (a check of the job alone). `stays`:
// it stands at the first trunk until the needle swings. `returns` (with `parked`): each return is heard from some metres off, the gauge read
// after it, and no tag hung, so that two trunks (`until`: 2) come one after the other.
const CELL = 2, MARKED = 62, STAND = 1.1, KEEPS_OFF = 3.6, AWAY = 5;

export async function doRingTest(cmd, wait, { plan, log = () => {}, at = async () => {}, now = Date.now, turn = null, gaze = null, along = null, pace = 3, until = 0, parked = false, stays = false, wrong = false, returns = false }) {
  const json = async (c) => JSON.parse(await cmd(c));
  const t0 = now(), prompts = new Set();
  let struck = 0, came = 0, was = null;
  const tags = async () => (await json('dangers')).filter((r) => r.kind === 'trunk_tags').sort((a, b) => a.n[0] - b.n[0]);
  const answer = (ok, why) => ({ ok, why, struck, came, prompts: [...prompts], seconds: Math.round((now() - t0) / 1000) });
  const flat = (a, b) => Math.hypot(a.x - b.x, a.z - b.z);
  const cellOf = (p) => [Math.floor(p.x / CELL), Math.floor(p.z / CELL)];
  const mid = (c) => ({ x: (c[0] + 0.5) * CELL, z: (c[1] + 0.5) * CELL });
  const open = (x, y) => x >= 0 && y >= 0 && x < plan.width && y < plan.height && plan.liftDist[y * plan.width + x] >= 0 && !['void', 'wall'].includes(plan.cells[0][y * plan.width + x]);
  const him = async () => { const o = (await json('state')).orderly ?? {}; return o.x === undefined ? { x: 1e6, z: 1e6 } : { x: o.x, z: o.z }; };
  const park = async (r) => {
    let best = null, far = -1;
    for (let y = 0; y < plan.height; y++) for (let x = 0; x < plan.width; x++) if (open(x, y) && flat(mid([x, y]), r) > far) { far = flat(mid([x, y]), r); best = mid([x, y]); }
    await cmd(`residentto 0 ${best.x} ${best.z}`);
  };
  // Creep stays held while it stands, as a player's finger does: a last step at a walk is heard.
  const halt = async () => { await cmd('move 0 0 0 1'); await cmd('stopwalk'); };
  /** On foot to a cell, the look along the way. `stop(state)`: ends it early. False if it was not reached. */
  const walk = async (c, { speed = pace, near = 0.4, stop = null } = {}) => {
    const goal = mid(c), end = now() + 90000;
    for (let k = 0; k < 10 && now() < end; k++) {
      await cmd(`walkto 0 ${c[0]} ${c[1]} ${speed}${speed < 2 ? ' creep' : ''}`);
      let s;
      do {
        await wait(84);
        s = await json('state');
        if (along && was && flat(s.me, was) > 0.05) await along(s.me.x - was.x, s.me.z - was.z);
        was = { x: s.me.x, z: s.me.z };
        if (s.me.status && s.me.status !== 'ok') { await halt(); return false; }
        if (flat(s.me, goal) <= near || (stop && stop(s))) { await halt(); return true; }
      } while (s.auto === 'walking' && now() < end);
      await halt();
      if (s.auto === 'interrupted') { await wait(1500); continue; }
      if (flat(s.me, goal) < 1.2) return true;
    }
    return false;
  };
  /** The same, wary of him: a way round where he stands, creeping while he is near. */
  const wary = async (c, near0 = 0.4, by = mid(c)) => {
    const end = now() + 60000, W = plan.width, goal = c[1] * W + c[0];
    while (now() < end) {
      const s = await json('state');
      if (s.me.status && s.me.status !== 'ok') return false;
      if (flat(s.me, by) < near0) return true;
      const h = s.orderly?.x === undefined ? { x: 1e6, z: 1e6 } : s.orderly, near = flat(h, s.me);
      if (near < 6 && s.orderly.mode && s.orderly.mode !== 'listening') { await halt(); await wait(200); continue; }
      const cost = new Map([[goal, 0]]), next = new Map(), todo = [[0, goal]];
      const [mx, my] = cellOf(s.me), me = my * W + mx;
      while (todo.length) {
        todo.sort((a, b) => b[0] - a[0]);
        const [d, k] = todo.pop();
        if (k === me) break;
        if (d > cost.get(k)) continue;
        const x = k % W, y = (k - x) / W;
        for (const [ax, ay] of [[1, 0], [-1, 0], [0, 1], [0, -1]]) {
          const nx = x + ax, ny = y + ay, nk = ny * W + nx;
          if (!open(nx, ny)) continue;
          const far = flat(mid([nx, ny]), h), nd = d + 1 + (far < 4.5 ? 40 : far < 7 ? 3 : 0);
          if (nd < (cost.get(nk) ?? 1e9)) { cost.set(nk, nd); next.set(nk, k); todo.push([nd, nk]); }
        }
      }
      const step = me === goal ? goal : next.get(me);
      if (step === undefined) return false;
      const to = [step % W, Math.floor(step / W)];
      await cmd(`walkto 0 ${to[0]} ${to[1]} ${near < 13 ? '1.2 creep' : pace}`);
      const until1 = now() + 4000;
      let q;
      do { await wait(84); q = await json('state'); if (along && was && flat(q.me, was) > 0.03) await along(q.me.x - was.x, q.me.z - was.z); was = { x: q.me.x, z: q.me.z }; } while (now() < until1 && q.auto === 'walking' && flat(q.me, mid(to)) > 0.4);
    }
    return false;
  };
  const beside = (p) => {
    const c = cellOf(p);
    const all = [c, [c[0] + 1, c[1]], [c[0] - 1, c[1]], [c[0], c[1] + 1], [c[0], c[1] - 1]].filter(([x, y]) => open(x, y));
    return all.sort((a, b) => flat(mid(a), p) - flat(mid(b), p))[0] ?? c;
  };
  const spot = (r, out) => ({ x: r.x + Math.sin(r.yaw) * out, z: r.z + Math.cos(r.yaw) * out });
  const face = async (r) => { const g = { x: spot(r, 0.17).x, y: 1.32, z: spot(r, 0.17).z }; if (turn) await turn(g); else await cmd(`face ${g.x} ${g.z} ${g.y}`); await wait(200); };
  const stand = async (r) => { const p = spot(r, STAND); await cmd('stopmove'); await cmd(`standme ${p.x} ${p.z} 0`); await wait(700); await face(r); };
  const hold = async (n, state) => {
    const said = await json('lock look');
    prompts.add(said.prompt);
    await cmd('use 1');
    const a = await json('lock');
    if (!a.ok) { await cmd('use -'); return false; }
    const end = now() + 4000;
    let r;
    do { await wait(60); r = (await tags())[n]; } while (r.state !== state && now() < end);
    await cmd('use -');
    return r.state === state;
  };

  /** Nearer than `off0` to trunk `r` he is drawn off it. */
  const lure = async (r, off0) => {
    // He stands there listening: a whistle from farther off, and gone from there.
    for (let tries = 0; tries < 3 && flat(await him(), r) < off0; tries++) {
      const h = await him(), me = (await json('state')).me;
      let far = null;
      for (let y = 0; y < plan.height; y++) for (let x = 0; x < plan.width; x++) {
        const d = open(x, y) ? flat(mid([x, y]), h) : 0;
        if (d >= 12.5 && d <= 16 && flat(mid([x, y]), r) >= off0 + 3 && (!far || flat(mid([x, y]), me) < flat(mid(far), me))) far = [x, y];
      }
      if (!far || !(await wary(far))) break;
      await at('whistle', r);
      await cmd('emote button');
      await wait(400);
      const back = await json('state');
      // Aside from his way there, creeping: a creep is hardly heard.
      let off = null, most = -1;
      const o = cellOf(back.me), n = Math.max(1, flat(h, back.me)), ux = (back.me.x - h.x) / n, uz = (back.me.z - h.z) / n;
      for (let y = o[1] - 4; y <= o[1] + 4; y++) for (let x = o[0] - 4; x <= o[0] + 4; x++) {
        const m = mid([x, y]), d = open(x, y) ? flat(m, back.me) : 0, aside = Math.abs((m.x - back.me.x) * uz - (m.z - back.me.z) * ux);
        if (d >= AWAY && d < 8 && aside - 0.3 * Math.abs(d - 6) > most) { most = aside - 0.3 * Math.abs(d - 6); off = [x, y]; }
      }
      if (off) await walk(off, { speed: 1.2 });
      const calm = now() + 9000;
      let q;
      do { await wait(250); q = await json('state'); } while (now() < calm && q.orderly.mode !== 'listening');
    }
  };

  let v = await tags();
  if (v.length !== 3) return answer(false, 'no ring test on this floor');
  const marks = v[0].marks ?? [];
  if (marks.length < 4) return answer(false, `no paint in the wood (${marks.length})`);
  let k = 0;
  for (let i = 0; i < 3; i++) {
    if (parked) await park(v[i]);
    // By the paint, one after the other, a look at the board where it leads on.
    for (; k < marks.length && !(marks[k][4] && Math.hypot(marks[k][0] - v[i].x, marks[k][1] - v[i].z) < 0.1); k++) {
      const p = { x: marks[k][0], z: marks[k][1] };
      if (flat(await him(), p) < 4.5) continue;   // he stands there: on to the next
      if (!(await wary(beside(p), 2.0, p))) return answer(false, `no way to mark ${k} (${JSON.stringify((await json('state')).me)})`);
      await at('mark', { n: [k], ...p });
      if (gaze && k % 3 === 0) await gaze({ x: p.x, y: 1.9, z: p.z });
    }
    k++;
    if (!parked) await lure(v[i], 11);   // nobody strikes with him standing by
    if (!(await wary(cellOf(spot(v[i], STAND))))) return answer(false, `no way to tag ${i + 1} (${JSON.stringify((await json('state')).me)})`);
    await stand(v[i]);
    await at('tag', v[i]);
    if (!(await hold(i, 'struck'))) return answer(false, `no strike (${JSON.stringify([await json('lock look'), (await json('state')).me])})`);
    struck++;
    const place = (await json('state')).me;
    await at('struck', v[i]);
    const from = await him();
    log(`tag ${i + 1} struck, he is ${flat(from, place).toFixed(0)} m off`);
    if (!parked && !(stays && i === 0)) {
      // Off the place: five metres, away from where he is, and then not a step.
      let best = null, worth = 1e9;
      const c = cellOf(place);
      for (let y = c[1] - 5; y <= c[1] + 5; y++) for (let x = c[0] - 5; x <= c[0] + 5; x++) {
        const d = open(x, y) ? flat(mid([x, y]), place) : 0;
        if (d >= AWAY && d < 9 && Math.abs(plan.liftDist[y * plan.width + x] - plan.liftDist[c[1] * plan.width + c[0]]) <= 5) {
          const w = d - 0.6 * Math.min(14, flat(mid([x, y]), from));
          if (w < worth) { worth = w; best = [x, y]; }
        }
      }
      if (best) await walk(best, { stop: (s) => s.orderly?.x !== undefined && flat(s.orderly, s.me) < 7 && flat(s.me, place) > 2.8 });
      if (turn) await turn({ x: place.x, y: 1.4, z: place.z });
      await at('aside', v[i]);
      const end = now() + 13000;
      let near = false;
      while (now() < end) {
        await wait(250);
        const s = await json('state');
        if (s.me.status && s.me.status !== 'ok') return answer(false, 'taken');
        if (s.orderly?.x !== undefined && flat(s.orderly, place) < 2.5) { if (!near) { near = true; came++; log('he came'); await at('came', v[i]); if (turn) await turn({ x: s.orderly.x, y: 1.6, z: s.orderly.z }); } }
      }
      if (flat(await him(), v[i]) < KEEPS_OFF) {
        await lure(v[i], KEEPS_OFF);
      }
      await at('back', v[i]);
      if (!(await wary(cellOf(spot(v[i], STAND))))) { const q = await json('state'); return answer(false, `not back at tag ${i + 1} (${q.me.status} at ${q.me.x.toFixed(0)} ${q.me.z.toFixed(0)}, he is ${flat(q.orderly, v[i]).toFixed(1)} m from it)`); };
      await stand(v[i]);
    }
    if (returns) {
      const c = cellOf(place), off = [];
      for (let y = c[1] - 4; y <= c[1] + 4; y++) for (let x = c[0] - 4; x <= c[0] + 4; x++) {
        const d = open(x, y) ? flat(mid([x, y]), place) : 0;
        if (d >= 3.5 && d < 7 && Math.abs(plan.liftDist[y * plan.width + x] - plan.liftDist[c[1] * plan.width + c[0]]) <= 3) off.push([x, y]);
      }
      off.sort((a, b) => flat(mid(a), place) - flat(mid(b), place));
      if (off.length) await walk(off[0], { speed: 2.4 });
      const g = spot(v[i], 0.17);
      if (turn) await turn({ x: g.x, y: 1.4, z: g.z });
      await at('aside', v[i]);
      const heard = now() + 12000;
      do { await wait(84); v = await tags(); } while (v[i].state !== 'read' && now() < heard);
      await at('return', v[i]);
      await wait(2600);
      await walk(cellOf(spot(v[i], STAND)), { speed: 2.4 });
      await stand(v[i]);
    }
    const end = now() + 12000;
    do { await wait(120); v = await tags(); } while (v[i].state !== 'read' && now() < end);
    if (v[i].state !== 'read' || v[i].n[1] < 0) return answer(false, `tag ${i + 1} never answered`);
    await at('read', v[i]);
    log(`tag ${i + 1} reads ${v[i].n[1]}`);
    if (until && i + 1 >= until) return answer(true, 'as far as asked');
    if (v[i].n[1] < MARKED && wrong && i === 0) { await hold(i, 'hung'); await at('fell', v[i]); }
    if (v[i].n[1] >= MARKED && !returns) {
      if (!(await hold(i, 'hung'))) return answer(false, `the tag did not hold (${JSON.stringify(await json('lock look'))})`);
      await at('hung', v[i]);
      return answer(true, 'the tag hangs');
    }
  }
  return answer(false, 'none of the three is hollow');
}
