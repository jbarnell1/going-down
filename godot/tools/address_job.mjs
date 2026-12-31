// WA1: does the Hanging Ward's required job, the wrong address (sim/dangers/wrong_address.gd), over the test channel as one player
// alone would: along the wire to each exchange, F held on the crank, on to the call button. It knows only what the screen is sent
// (`dangers`), walks by the Ward's own ways (`wardroute`) and presses F only on the prompt the screen shows (`lock look`).
//   doCallLine(cmd, wait, { log, at, now, turn, look, gaze, pace, until, flee, toy, dud }) -> { ok, why, cranks, prompts, seconds, parts, fled }
// `at(stage, record)` is called at each step (exchange, cranked, station); `now`, `turn`, `look` are a film's own clock and looks
// (tools/film.mjs); `pace` how fast it walks (m/s). `until`: stop after so many exchanges. `flee`: where the crank has drawn the
// Rigger, run from it over the walkway they came by, look back, and once he has come close and searches, creep on (he hears no
// creeping) to a few metres from him, and wait there until he has gone. `signs` in the answer: what the screen says of
// the lift at the start and after each exchange (which house the button is in is said after the last one only); `rang`: each ring this
// screen has played, [stop, seconds after its lamp]. `unwired`: on the last leg the look is on the way alone, never on the wire.
const SPEED = 3;

export async function doCallLine(cmd, wait, { log = () => {}, at = async () => {}, now = Date.now, turn = null, look = null, gaze = null, pace = SPEED, until = 0, flee = false, sprint = false, unwired = false, toy = 0, dud = false }) {
  const json = async (c) => JSON.parse(await cmd(c));
  const t0 = now();
  const prompts = new Set();
  const parts = [], signs = [];
  let cranks = 0, fled = 0;
  const exchanges = async () => (await json('dangers')).filter((r) => r.kind === 'wrong_address').sort((a, b) => a.n[0] - b.n[0]);
  let rang = [];
  const answer = (ok, why) => ({ ok, why, rang, cranks, fled, prompts: [...prompts], parts, signs, seconds: Math.round((now() - t0) / 1000) });
  const flat = (a, b) => Math.hypot(a.x - b.x, a.z - b.z);
  const point = (p) => ({ x: p[0], y: p[1], z: p[2] });
  const sign = async () => signs.push((await json('late')).clockLine ?? '');
  const encounter = async () => (await json('late')).ward?.encounter ?? '';
  let yaw = null, pitch = 0;
  const aim = async (goal, up, by) => {
    if (yaw === null) yaw = ((await json('state')).client?.yaw ?? 0) * 180 / Math.PI;
    yaw += (((goal - yaw + 540) % 360) - 180) * by; pitch += (up - pitch) * by;
    if (look) await look(yaw, pitch); else await cmd(`look ${yaw.toFixed(3)} ${pitch.toFixed(3)}`);
  };
  /** Walks there, the look on the wire a few metres on where there is one, else the way it goes. `sprint`, `creep`, `stop()`: ends it early. */
  const goTo = async (to, { wire = [], sprint = false, creep = false, stop = null, radius = 0.35 } = {}) => {
    let way = [], leg = 0, s = await json('state'), still = 0, last = null;
    const route = async () => {
      const r = await json(`wardroute ${to.x} ${to.z} ${radius} ${to.y}`);
      way = (Array.isArray(r) ? r : []).map(point); leg = 0;
      return way.length > 0;
    };
    if (!(await route())) return false;
    const end = now() + 120000;
    while (now() < end) {
      s = await json('state');
      if (stop && await stop(s)) { await cmd('stopmove'); return null; }
      if (s.me.status && s.me.status !== 'ok') { await cmd('stopmove'); return false; }
      while (leg < way.length - 1 && flat(way[leg], s.me) < 0.3) leg++;
      const p = way[leg];
      if (leg === way.length - 1 && flat(p, s.me) < 0.25) { await cmd('stopmove'); return true; }
      still = last && flat(last, s.me) < 0.02 ? still + 1 : 0; last = s.me;
      if (still > 40) { still = 0; if (!(await route())) return false; continue; }
      const on = way[Math.min(leg + 5, way.length - 1)];
      let seen = on, up = -4;
      if (wire.length) {
        // The wire beside them, a few metres on.
        let k = 0; for (let i = 1; i < wire.length; i++) if (flat(wire[i], s.me) < flat(wire[k], s.me)) k = i;
        const w = wire[Math.min(k + 5, wire.length - 1)];
        const off = Math.abs((((Math.atan2(-(w.x - s.me.x), -(w.z - s.me.z)) - Math.atan2(-(on.x - s.me.x), -(on.z - s.me.z))) * 180 / Math.PI + 540) % 360) - 180);
        if (off < 70 && flat(w, s.me) > 1.5) { seen = w; up = Math.min(24, Math.atan2(w.y - s.me.y - 1.65, flat(w, s.me)) * 180 / Math.PI); }
      }
      if (flat(seen, s.me) > 0.2) await aim(Math.atan2(-(seen.x - s.me.x), -(seen.z - s.me.z)) * 180 / Math.PI, up, 0.18);
      const a = yaw * Math.PI / 180, dx = p.x - s.me.x, dz = p.z - s.me.z, n = Math.hypot(dx, dz) || 1, v = Math.min(1, pace / SPEED);
      await cmd(`move ${((-Math.sin(a) * dx - Math.cos(a) * dz) / n * v).toFixed(3)} ${((Math.cos(a) * dx - Math.sin(a) * dz) / n * v).toFixed(3)} ${sprint ? 1 : 0} ${creep ? 1 : 0}`);
      await wait(42);
    }
    await cmd('stopmove');
    return false;
  };
  const face = async (p) => {
    if (turn) { await turn(p); yaw = null; pitch = 0; } else await cmd(`face ${p.x} ${p.z} ${p.y}`);
    await wait(200);
  };

  let ex = await exchanges();
  if (ex.length !== 2) return answer(false, 'no call line on this floor');
  const line = ex[0].line.map((l) => l.map(point));
  await sign();
  if (gaze) { await gaze(line[0][0]); yaw = null; }
  for (let i = 0; i < 2; i++) {
    const stand = point(ex[i].stand), hub = point(ex[i].hub);
    if (toy) {
      // DF6: whoever goes on only while he is not at the exchange's house. Before the first a loud run brings him there; then back
      // at a creep to `toy` metres, a wind-up toy set down (`dud`: the same stop, nothing set down), and near again at a creep.
      const ward = async () => (await json('late')).ward ?? {};
      const his = async () => { const w = await ward(); return /warning|climbing|searching|lingering/.test(w.encounter ?? '') ? Number(w.house) : -1; };
      const home = Number(ex[i].n[1]), say = async (what) => { const w = await ward(), m = (await json('state')).me; log(`${((now() - t0) / 1000).toFixed(1)} s: ${what}; he is ${w.encounter} at house ${w.house}, the exchange is in house ${home}; ${flat(stand, m).toFixed(1)} m from it, ${m.status}`); };
      const until9 = async (s) => flat(stand, s.me) < 9;
      if (await goTo(stand, { wire: line[i], stop: until9 }) === false) return answer(false, 'no way near the exchange');
      await say('near the exchange');
      if (i === 0) {
        await cmd('move 1 0 1 0'); await wait(400); await cmd('stopmove');
        for (const end = now() + 12000; now() < end && await his() !== home;) await wait(250);
        await say('after the run'); await at('he_came');
        const back = line[0].filter((q) => flat(q, stand) > toy).at(-1) ?? line[0][0];
        if (await goTo({ x: back.x, y: back.y - 2.24, z: back.z }, { creep: true, radius: 1.2 }) === false) return answer(false, 'no way back');
        if (!dud) { await cmd('inv key 1'); await wait(200); await cmd('inv key use'); } else await wait(200);
        await say(dud ? 'nothing set down' : 'the toy is set down'); await at(dud ? 'no_toy' : 'toy');
        await goTo(stand, { creep: true, stop: until9 });
        await say('near again');
      }
      for (const end = now() + 90000; now() < end && await his() === home;) await wait(250);
      await say('goes in'); await at('goes_in');
    }
    if (await goTo(stand, { wire: line[i] }) !== true) return answer(false, `no way to exchange ${i + 1} (${JSON.stringify((await json('state')).me)})`);
    await face(hub);
    await at('exchange', ex[i]);
    for (let tries = 0; tries < 8 && ex[i].state !== 'done'; tries++) {
      const said = await json('lock look');
      prompts.add(said.prompt);
      await cmd('use 1');
      const a = await json('lock');
      if (!a.ok) { await cmd('use -'); return answer(false, `F is not the crank's (${JSON.stringify([said, a, (await json('state')).me])})`); }
      const end = now() + 15000;
      do {
        await wait(84);
        ex = await exchanges();
      } while (ex[i].state !== 'done' && now() < end);
      await cmd('use -');
      cranks++;
      parts.push(+Number(ex[i].n[2]).toFixed(2));
      { const w = (await json('late')).ward ?? {}; log(`the crank is through: he is ${w.encounter} at house ${w.house}, the exchange is in house ${ex[i].n[1]}`); }
      if (!(flee && /warning|climbing|searching/.test(await encounter()))) { if (ex[i].state === 'done') await sign(); continue; }
      // His line: out of the house and over the walkway, then back once he has gone.
      fled++;
      await at('runs', ex[i]);
      yaw = null;
      // Out over the way they came, to where the house's front can be seen: that is the side he reaches in by.
      const h = (await json('late')).wardModel.layoutHouses[ex[i].n[1]], th = -Math.PI / 2 * h.facing, front = { x: -Math.sin(th), z: -Math.cos(th) };
      const ahead = (p) => (p.x - stand.x) * front.x + (p.z - stand.z) * front.z;
      const seen = line[i].filter((p) => ahead(p) > 5 && flat(p, stand) > 9 && flat(p, stand) < 20).sort((a, b) => flat(a, stand) - flat(b, stand));
      const back = seen[0] ?? line[i][Math.floor(line[i].length * 0.35)];
      const away = { x: back.x, y: back.y - 2.24, z: back.z };
      const door = { x: stand.x + front.x * 3, y: stand.y + 1.2, z: stand.z + front.z * 3 };
      await goTo(away, { sprint, radius: 1.2 });
      if (turn) { await turn(door); yaw = null; } else await cmd(`face ${door.x} ${door.z} ${door.y}`);
      await at('away', ex[i]);
      const calm = now() + 90000;
      const on = i === 0 ? point(ex[1].stand) : { x: line[2].at(-1).x, y: line[2].at(-1).y - 1.22, z: line[2].at(-1).z };
      // Where his arm goes in at (it may be drawn in for a while: then where it last was).
      let arm = null;
      const him = async () => { const q = (await json('late')).ward?.armPoints?.[0]; if (q) arm = point(q); return arm; };
      let came = false, since = now(), crept = false;
      for (let e = await encounter(), was = ''; now() < calm && e !== 'idle'; e = await encounter()) {
        if (e !== was) since = now();
        came ||= e === 'climbing';
        // His hand is in the house and he hears no creeping: whoever stands still now does it for nothing.
        if (e === 'searching' && !crept && now() - since > (came ? 4000 : 14000)) {
          crept = true;
          log(`${((now() - t0) / 1000).toFixed(1)} s: creeps on`);
          yaw = null;
          let k = 0;
          await goTo(on, { creep: true, radius: i === 0 ? 0.35 : 0.9, stop: async (s) => { if (k++ % 6) return false; const q = await him(); return (q && flat(q, s.me) < 5) || (await encounter()) !== 'searching'; } });
          const q = await him(), m = (await json('state')).me;
          log(`${((now() - t0) / 1000).toFixed(1)} s: stops at ${m.x.toFixed(1)},${m.y.toFixed(1)},${m.z.toFixed(1)}, ${q ? flat(q, m).toFixed(1) + ' m from his arm' : 'his arm was not out'}`);
          if (turn) { await turn(q ? q : door); yaw = null; }
        }
        if (e !== was) { const m = (await json('state')).me; log(`${((now() - t0) / 1000).toFixed(1)} s: ${m?.status !== 'ok' ? JSON.stringify(((await json('late')).events ?? []).filter((x) => /caught|web|line|hear|down|grab/i.test(x.type)).slice(-5)).slice(0, 700) : ''} he is ${e || 'gone, and the floor'}; me ${m?.x?.toFixed(1)},${m?.y?.toFixed(1)},${m?.z?.toFixed(1)} ${m?.status}`); was = e; }
        await wait(250);
      }
      if ((await json('state')).me.status !== 'ok') return answer(false, 'taken');
      await at('calm', ex[i]);
      ex = await exchanges();
      if (ex[i].state === 'done') await sign();
      if (ex[i].state !== 'done') { await goTo(stand); await face(hub); }
    }
    if (ex[i].state !== 'done') return answer(false, `exchange ${i + 1} is ${ex[i].state}`);
    await at('cranked', ex[i]);
    log(`exchange ${i + 1} connected`);
    yaw = null;
    if (until && i + 1 >= until) return answer(true, 'as far as asked');
  }
  const last = line[2].at(-1);
  if (await goTo({ x: last.x, y: last.y - 1.22, z: last.z }, { wire: unwired ? [] : line[2], radius: 0.9 }) !== true) return answer(false, 'no way to the call button');
  rang = (await json('dangers')).find((r) => r.rang)?.rang ?? [];
  await face(last);
  await at('station', ex[1]);
  if (/BUTTON IS IN/.test(signs[0] + signs[1]) || !/BUTTON IS IN/.test(signs[2])) return answer(false, 'the button\'s house is named at the wrong time');
  return answer(true, 'connected');
}
