// BL1: does the Reactor's required job, borrowed light (sim/dangers/borrowed_light.gd), over the test channel as one player alone
// would: into the hall, to the fuse while the lights hold, takes it at the cut, sends the light on at the levers until the
// panel has it, and puts the fuse in. It knows only what the screen is sent (`late`, `dangers`) and holds F only on the prompt
// the screen shows. The four are there and hunt as they always do: it runs from one that runs, and creeps past one that looks about.
//   doBorrowedLight(cmd, wait, { plan, log, at, now, turn, pace, only }) -> { ok, why, sent, prompts, seconds, downs }
// `only`: stop once the first lever is worked.
// `careful`: a person alone who takes care, not speed (carefully, below), in place of the hurrying player once the lights
// have failed. It needs `look(yaw, pitch)` (degrees) and the film's clock running (`filmsees` answers only then).
// `ahead`: a crewmate at the lever between C and B who waits there for the cut, sends the light ahead and watches from the lever.
// `left`: the light goes to A before this player has moved (as by a friend's hand), who crosses what is dark to it.
// `at(stage, record)` is called at each step (hall, fuse, cut, taken, lever, sent, panel, done); `now` and `turn` are a film's
// own clock and slow look (tools/film.mjs); `pace` how fast it walks (m/s).
const CELL = 2, LEVER = [0, 1.02, 0.6], FACE = 0.07, LETTERS = ['A', 'B', 'C'];

/** A point in a record's own frame, in the world. */
const spotOf = (r, p) => ({ x: r.x + p[0] * Math.cos(r.yaw) + p[2] * Math.sin(r.yaw), y: p[1], z: r.z - p[0] * Math.sin(r.yaw) + p[2] * Math.cos(r.yaw) });

export async function doBorrowedLight(cmd, wait, { plan, log = () => {}, at = async () => {}, now = Date.now, turn = null, pace = 3, only = false, left = false, along = null, gaze = null, tour = false, ahead = false, careful = false, look: aim = null }) {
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
  if (careful) return carefully({ cmd, wait, json, levers, lit, late, me, look, go, until, at, now, aim, log, only, prompts, sent, answer, fuse, cab, station: l.station });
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
    // The lever that brings it a section nearer the panel, from the side this player is on: C to B, then B to A.
    const line = where - 1;
    const r = ls[line];
    const stand = { ...spotOf(r, [0, 0, 1 - FACE]) };
    stand.z += m.z > r.z ? 1 : -1;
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
    if (!moved && (await me()).status === 'down') return answer(false, 'caught at the lever');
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

// --- the careful person ----------------------------------------------------------------------------------------------
// One player alone who takes care, after the judge's "careful person" (jobs-b/2/solo.gd): always creeps while it carries
// (the real creep: Ctrl held with the movement keys, `move f r 0 1`, so speed, eye height and noise are a player's), keeps
// 4 m from each of the four that it KNOWS of, waits out of their sight while there is no way, comes to 3 m after 15 s of
// waiting on one leg, steps back from one that is up and comes within its berth, looks round as it goes, and runs only from one
// that runs at it.
// What it knows of the four: one the screen draws (`filmsees`, with a clear line from the camera) within 50 degrees to either
// side of the gaze and 12 m; or one heard: walking within 5 m, running within 12 m, crawling within 4 m. Remembered 6 s.
// WHERE IT KNOWS MORE THAN A PERSON: a heard one's exact place and gait (`late`; a person gets a direction and a guess); a
// seen one's exact place; `filmsees` takes no account of the dark beyond the 12 m here; the floor's whole plan (walls, rooms,
// crawl, engine, both levers, the panel) as by somebody who has learned the floor; which section has the light. The line of
// sight it fears is its own reckoning from the plan, not the rules'. The truth of all four is read ONLY to write the log.
const SEE = 12, CONE = 50, HEAR_WALK = 5, HEAR_RUN = 12, HEAR_CRAWL = 4, MEMORY = 6, BERTH = 4, NERVE = 3, PATIENCE = 15;
const DEG = 180 / Math.PI;
const wrap = (a) => ((a + 540) % 360) - 180;

async function carefully({ cmd, wait, json, levers, lit, late, me, look, go, until, at, now, aim, log, only, prompts, sent, answer, fuse, cab, station }) {
  const plan = await json('plan'), W = plan.width, H = plan.height;
  const roomAt = new Int32Array(W * H).fill(-1);
  for (const r of plan.rooms) if (r.level === 0) for (let y = r.y; y < r.y + r.h; y++) for (let x = r.x; x < r.x + r.w; x++) roomAt[y * W + x] = r.id;
  const doors = new Set(plan.doors.filter((d) => d.level === 0).flatMap((d) => [`${d.ay * W + d.ax}:${d.by * W + d.bx}`, `${d.by * W + d.bx}:${d.ay * W + d.ax}`]));
  const kind = plan.cells[0];
  const floorAt = (c) => ['corridor', 'room', 'landing'].includes(kind[c]);
  const step = (a, b) => floorAt(a) && floorAt(b) && (roomAt[a] >= 0 && roomAt[a] === roomAt[b] || kind[a] === 'corridor' && kind[b] === 'corridor' || doors.has(`${a}:${b}`));
  const cellOf = (x, z) => Math.floor(z / CELL) * W + Math.floor(x / CELL);
  const mid = (c) => ({ x: (c % W + 0.5) * CELL, z: (Math.floor(c / W) + 0.5) * CELL });
  const engine = cellOf(station.rotor.at[0], station.rotor.at[2]);
  const crawl = new Set(station.crawl.map((c) => c[1] * W + c[0]));
  const [hx, hz, hw, hd] = station.hall;
  const next = (c) => [c - W, c + 1, c + W, c - 1].filter((n) => n >= 0 && n < W * H && Math.abs(n % W - c % W) <= 1 && n !== engine && step(c, n));
  const sight = (a, b) => {
    const n = Math.ceil(Math.hypot(b.x - a.x, b.z - a.z) / 0.2);
    let was = cellOf(a.x, a.z);
    for (let i = 1; i <= n; i++) {
      const c = cellOf(a.x + (b.x - a.x) * i / n, a.z + (b.z - a.z) * i / n);
      if (c === was) continue;
      const dx = c % W - was % W, dy = Math.floor(c / W) - Math.floor(was / W);
      if (dx && dy) { if (!(step(was, was + dx) && step(was + dx, c) || step(was, was + dy * W) && step(was + dy * W, c))) return false; }
      else if (!step(was, c)) return false;
      was = c;
    }
    return true;
  };

  const known = new Map();   // seat -> { x, z, t, run }
  let m = await me(), yaw = 0, pitch = -8, heading = 0, truth = [], power = 0, ticks = 0, cut = null, note = '', way = '';
  const secs = () => now() / 1000;
  const flat = (a) => Math.hypot(a.x - m.x, a.z - m.z);
  const towards = (x, z) => Math.atan2(-(x - m.x), -(z - m.z)) * DEG;
  const sense = async () => {
    const see = await json('filmsees'), l = await late();
    m = await me();
    power = l.reactor?.power ?? power;
    truth = l.reactor?.crew ?? [];
    const t = secs();
    for (const f of see.figures ?? []) {
      const seat = Number(/seat (\d+)/.exec(f.who)?.[1]), p = { x: f.at[0], z: f.at[2] };
      if (f.clear && flat(p) <= SEE && Math.abs(wrap(towards(p.x, p.z) - yaw)) <= CONE) known.set(seat, { ...p, t, run: f.who.includes('pursuing'), lies: f.who.includes('lying') });
    }
    truth.forEach((b, i) => {
      const p = { x: b[0], z: b[2] }, ear = { zombie_run: HEAR_RUN, zombie_walk: HEAR_WALK, zombie_crawl: HEAR_CRAWL }[b[5]] ?? 0;
      if (flat(p) <= ear) known.set(i + 1, { ...p, t, run: b[5] === 'zombie_run', lies: false });
    });
    for (const [k, v] of known) if (t - v.t > MEMORY) known.delete(k);
  };
  const them = () => [...known.values()];
  const chased = (d) => them().some((q) => q.run && flat(q) < d);
  const describe = () => truth.map((b, i) => `${i + 1}:${b[5].replace('zombie_', '')} ${Math.hypot(b[0] - m.x, b[2] - m.z).toFixed(1)}m (${b[0].toFixed(1)},${b[2].toFixed(1)})${known.has(i + 1) ? ' known' : ''}`).join(' ');
  const turnTo = async (to, up = -8, most = 25) => {
    yaw += Math.max(-most, Math.min(most, wrap(to - yaw)));
    pitch = up;
    if (aim) await aim(yaw, pitch); else await cmd(`look ${yaw.toFixed(2)} ${pitch.toFixed(2)}`);
  };
  /** The gaze that goes round: ahead, left, behind, right, 0.8 s each. */
  const around = () => turnTo(heading + 90 * (Math.floor(secs() / 0.8) % 4));
  /** One tick on the keys: toward `p` (or standing), creeping or sprinting, whatever way the head is turned. */
  const press = async (p, sprint = false) => {
    let f = 0, r = 0;
    if (p) {
      const dx = p.x - m.x, dz = p.z - m.z, n = Math.hypot(dx, dz) || 1, a = yaw / DEG, k = Math.min(1, n / 0.15);
      f = (-Math.sin(a) * dx - Math.cos(a) * dz) / n * k;
      r = (Math.cos(a) * dx - Math.sin(a) * dz) / n * k;
      heading = Math.atan2(-dx, -dz) * DEG;
    }
    await cmd(`move ${f.toFixed(3)} ${r.toFixed(3)} ${sprint ? 1 : 0} ${sprint ? 0 : 1}`);
    await wait(84);
    if (++ticks % 6 === 0) log(`careful ${cut === null ? '-' : (secs() - cut).toFixed(0)} ${note} me ${m.x.toFixed(1)},${m.z.toFixed(1)} ${m.status} ${sprint ? 'sprint' : 'creep'} yaw ${yaw.toFixed(0)} to ${p ? `${p.x.toFixed(1)},${p.z.toFixed(1)}` : '-'} way ${way} | ${describe()}`);
  };
  /** The next point to steer at on a way of cells: the middle of the cell stood in first, where that is needed to clear a corner. */
  const along = (path, end) => {
    if (path.length < 2) return path.length && cellOf(end.x, end.z) === path[0] ? end : path.length ? mid(path[0]) : null;
    const a = mid(path[0]), b = mid(path[1]);
    const off = a.x === b.x ? Math.abs(m.x - a.x) : Math.abs(m.z - a.z);
    if (off > 0.35 && !(roomAt[path[0]] >= 0 && roomAt[path[0]] === roomAt[path[1]])) return a;
    return path.length === 2 && cellOf(end.x, end.z) === path[1] ? end : b;
  };
  /** Cheapest ways from here over the cells `shut` does not close. */
  const spread = (from, shut) => {
    const cost = new Array(W * H).fill(Infinity), back = new Array(W * H).fill(-1), done = new Set(), open = [from];
    cost[from] = 0;
    while (open.length) {
      let bi = 0;
      for (let i = 1; i < open.length; i++) if (cost[open[i]] < cost[open[bi]]) bi = i;
      const c = open.splice(bi, 1)[0];
      if (done.has(c)) continue;
      done.add(c);
      for (const n of next(c)) {
        if (done.has(n) || shut(n)) continue;
        const p = mid(n), w = p.x >= hx && p.x < hx + hw && p.z >= hz && p.z < hz + hd && Math.abs(p.z - (hz + hd / 2)) < 6 ? 4 : 1;
        if (cost[c] + w < cost[n]) { cost[n] = cost[c] + w; back[n] = c; open.push(n); }
      }
    }
    const to = (c) => { const out = []; for (let k = c; k >= 0; k = back[k]) out.unshift(k); return out; };
    return { cost, done, to };
  };

  /** Creeps to `goal` until `there()`. false: down, or the time it was given is up. */
  const travel = async (goal, there, what) => {
    let berth = BERTH, waited = 0, plannedAt = -1, path = [], end = goal, still = null, stillAt = secs(), nudge = 0, nudgeTo = null;
    const limit = secs() + 600;
    while (secs() < limit) {
      await sense();
      if (m.status !== 'ok') return false;
      if (there()) { await cmd('move 0 0 0 1'); return true; }
      const t = secs(), here = cellOf(m.x, m.z), flee = chased(10);
      const q = them();
      if (t - plannedAt >= 0.25 || !path.length) {
        const passed = plannedAt < 0 ? 0 : t - plannedAt;
        plannedAt = t;
        const bad = (c) => {
          if (crawl.has(c)) return false;
          const p = mid(c);
          return q.some((k) => { const d = Math.hypot(k.x - p.x, k.z - p.z); return d < berth && (d < 1.5 || sight(k, p)); });
        };
        if (flee) {
          note = `${what} FLEES`;
          const w = spread(here, (c) => q.some((k) => k.run && Math.hypot(k.x - mid(c).x, k.z - mid(c).z) < 2));
          let best = -Infinity, pick = here;
          for (const c of w.done) {
            const p = mid(c), d = Math.min(...q.filter((k) => k.run).map((k) => Math.hypot(k.x - p.x, k.z - p.z)));
            const score = Math.min(d, 16) - 0.35 * w.cost[c] + (crawl.has(c) ? 8 : 0);
            if (score > best) { best = score; pick = c; }
          }
          path = w.to(pick);
          end = mid(pick);
        } else {
          const w = spread(here, bad), goalCell = cellOf(goal.x, goal.z);
          // One that is up has come close, or there is no way on and this is no place to stay: back from them all, past what
          // must be passed, and to the crawl where that is near (they never go in).
          const close = q.some((k) => { const d = flat(k); return !k.lies && d < berth - 0.3 && (d < 1.8 || sight(k, m)); });
          if (!crawl.has(here) && (close || bad(here) && (goalCell === here || !w.done.has(goalCell)))) {
            note = `${what} backs off`;
            waited += passed;
            const b = spread(here, (c) => q.some((k) => Math.hypot(k.x - mid(c).x, k.z - mid(c).z) < 1.2));
            let best = -Infinity, pick = here;
            for (const c of b.done) {
              const p = mid(c), d = Math.min(...q.map((k) => Math.hypot(k.x - p.x, k.z - p.z) + (sight(k, p) ? 0 : 3)));
              const score = Math.min(d, 9) - 0.6 * b.cost[c] + (crawl.has(c) ? 4 : 0);
              if (score > best) { best = score; pick = c; }
            }
            path = b.to(pick);
            end = mid(pick);
          } else if (w.done.has(goalCell)) { note = `${what} berth ${berth}`; path = w.to(goalCell); end = goal; }
          else {
            // No way now: stay where nobody sees me, or get there.
            waited += passed;
            if (waited >= PATIENCE && berth === BERTH) { berth = NERVE; log(`careful ${what}: waited ${PATIENCE} s, comes to ${NERVE} m`); }
            note = `${what} waits ${waited.toFixed(0)}`;
            const safe = (p) => !q.some((k) => Math.hypot(k.x - p.x, k.z - p.z) < 7 && sight(k, p));
            let pick = -1;
            if (!bad(here) && safe(mid(here))) pick = here;
            else {
              let best = Infinity;
              for (const c of w.done) if (w.cost[c] < 8 && !bad(c) && w.cost[c] < best && safe(mid(c))) { best = w.cost[c]; pick = c; }
              if (pick < 0) {
                let far = -1;
                for (const c of w.done) { if (w.cost[c] >= 6) continue; const d = Math.min(Infinity, ...q.map((k) => Math.hypot(k.x - mid(c).x, k.z - mid(c).z))); if (d > far) { far = d; pick = c; } }
              }
            }
            path = w.to(pick);
            end = mid(pick);
          }
        }
      }
      way = path.slice(0, 6).map((c) => `${mid(c).x},${mid(c).z}`).join(' ');
      // The way's first cells already walked.
      const i = path.indexOf(here);
      if (i > 0) path = path.slice(i);
      let p = along(path, end);
      if (p && Math.hypot(p.x - m.x, p.z - m.z) < 0.08) p = null;
      await around();
      // Something solid in the way that the cells do not show: a step aside.
      if (!still || Math.hypot(m.x - still.x, m.z - still.z) > 0.25 || !p) { still = { x: m.x, z: m.z }; stillAt = t; }
      else if (t - stillAt > 2.5) {
        const d = { x: p.x - m.x, z: p.z - m.z }, n = Math.hypot(d.x, d.z) || 1, side = ++nudge % 2 ? 1 : -1;
        nudgeTo = { until: t + 0.7, x: -d.z / n * side, z: d.x / n * side };
        log(`careful STUCK at ${m.x.toFixed(2)},${m.z.toFixed(2)} on the way to ${p.x.toFixed(1)},${p.z.toFixed(1)} (${what})`);
        stillAt = t;
      }
      if (nudgeTo && t < nudgeTo.until) p = { x: m.x + nudgeTo.x, z: m.z + nudgeTo.z };
      const sprint = flee && !!p && !crawl.has(here) && !(path[1] !== undefined && crawl.has(path[1]));
      await press(p, sprint);
    }
    return false;
  };

  /** Stands (still creeping), looks at `knob` and holds F until `done()`; gives way to one that runs at it. */
  const work = async (knob, done, ms) => {
    const end = now() + ms;
    const up = () => Math.atan2(knob.y - ((m.y ?? 0) + (m.eye ?? 1.0)), Math.max(0.2, flat(knob))) * DEG;
    await cmd('move 0 0 0 1');
    for (let i = 0; i < 12 && Math.abs(wrap(towards(knob.x, knob.z) - yaw)) > 2; i++) { await sense(); await turnTo(towards(knob.x, knob.z), up()); await wait(42); }
    await turnTo(towards(knob.x, knob.z), up(), 360);
    await wait(84);
    await cmd('use 1');
    let out = 'nothing', lock = null;
    while (now() < end) {
      await wait(84);
      await sense();
      const a = await json('lock');
      lock = a;
      prompts.add(a.prompt);
      if (await done()) { out = 'done'; break; }
      if (m.status !== 'ok') { out = 'down'; break; }
      if (chased(6)) { out = 'chased'; break; }
    }
    await cmd('use -');
    return { out, lock };
  };

  const lost = async (where) => {
    await sense();
    await cmd('stopmove');
    log(`careful LOST ${where} at ${m.x.toFixed(1)},${m.z.toFixed(1)}, ${cut === null ? '-' : (secs() - cut).toFixed(0)} s after the cut | ${note} | ${describe()}`);
    return { ...answer(false, `${m.status !== 'ok' ? 'caught' : 'still waiting'} ${where}, ${cut === null ? '-' : Math.round(secs() - cut)} s after the cut (${note})`), careful: true };
  };

  if (!(await go(fuse, 1.4))) return answer(false, 'caught on the way to the fuse');
  await at('fuse', fuse);
  await look(fuse);
  m = await me();
  if (!(await until(async () => (await late()).reactor.power === 1, 60000))) return answer(false, 'the power never went');
  cut = secs();
  await cmd('move 0 0 0 1');
  await at('cut', fuse);
  yaw = ((await json('state')).client?.yaw ?? 0) * DEG;
  heading = yaw;
  await cmd('use 1');
  const took = await until(async () => { const x = await late(); prompts.add(x.prompt); return x.reactor.holder === x.me; }, 3000);
  await cmd('use -');
  if (!took) return answer(false, `the fuse was not taken ("${(await late()).prompt}")`);
  await at('taken', fuse);

  let dead = 0;
  while (true) {
    await sense();
    if (m.status !== 'ok') return lost('between jobs');
    const ls = await levers(), where = lit(ls);
    if (where <= 0) break;
    const line = where - 1, r = ls[line];
    const stand = spotOf(r, [0, 0, 1 - FACE]);
    stand.z += m.z > r.z ? 1 : -1;
    const knob = spotOf(r, LEVER);
    const there = () => cellOf(m.x, m.z) === cellOf(stand.x, stand.z) && (flat(stand) < 0.3 || flat(knob) < 1.0 && flat(stand) < 0.7) && !chased(6);
    if (!(await travel(stand, there, `lever ${line}`))) return lost(`on the way to lever ${line}`);
    await at('lever', r);
    const { out, lock } = await work(knob, async () => lit(await levers()) !== where, 4000);
    if (out === 'down') return lost(`at lever ${line}`);
    if (out === 'done') { sent.push(LETTERS[lit(await levers())]); log(`lever ${line}: light in ${sent.at(-1)}, ${(secs() - cut).toFixed(0)} s after the cut`); dead = 0; await at('sent', r); if (only) return answer(true, 'one lever'); continue; }
    log(`careful lever ${line}: ${out} ${JSON.stringify(lock)} me ${m.x.toFixed(2)},${m.z.toFixed(2)} yaw ${yaw.toFixed(0)} knob ${knob.x.toFixed(2)},${knob.z.toFixed(2)}`);
    if (out === 'nothing' && ++dead >= 3) return { ...answer(false, `the lever did nothing (${JSON.stringify(lock)}, ${JSON.stringify(m)})`), careful: true };
  }
  const panel = () => flat(cab) < 1.5 && !chased(6);
  dead = 0;
  while (true) {
    // Before the panel, where a person stands to it: the nearest floor to it.
    if (!(await travel(cab, panel, 'panel'))) return lost('on the way to the panel');
    await at('panel', cab);
    const { out } = await work(cab, async () => (await late()).reactor.power === 2, 3000);
    if (out === 'done') break;
    if (out === 'down') return lost('at the panel');
    log(`careful panel: ${out} "${(await late()).prompt}"`);
    if (out === 'nothing' && ++dead >= 3) return answer(false, `the panel took no fuse ("${(await late()).prompt}")`);
  }
  await cmd('stopmove');
  const took2 = Math.round(secs() - cut);
  log(`careful WON: power ${took2} s after the cut`);
  await at('done', cab);
  return { ...answer(true, 'the power is back'), careful: true, cutToPower: took2 };
}
