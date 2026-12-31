// AV7F: films the real game, picture and sound, over its test channel, for review.
//   node godot/tools/film.mjs <exe or engine console exe> --floor=1 --seed=N --out=<dir> --name=<clip>
//     [--seconds=40] [--res=1280x720] [--port=4970] [--route=approach|lift|prison|meet|calm|beds|sign|piece|ring|address|light] [--panel=1] [--headless]
//     [--engine-arg=<x> (repeatable: passed to the engine, e.g. --engine-arg=--rendering-method --engine-arg=forward_plus)]
// The engine's movie writer records at 24 frames a second (--write-movie, --fixed-fps). The test channel's `film 24`
// makes the game's clock follow those frames and `wait N` steps it, so the same floor, seed and route give the same
// commands on the same frames. A window is opened (run it under the owner's window rules); --headless is a dry run of
// the route with no window and no clip (to try a seed). Routes:
//   approach  the arrival, walk to the resident until it is seen close, look away, look back, withdraw to the lift;
//   lift      the ride and the arrival, standing still;
//   prison    the Prison: walk out of the lift, look round, walk back;
//   meet      AV7G: go where that floor's resident really is or comes, meet it, and see what follows. The resident keeps its own
//             rule; the player walks, sprints, looks and stands still. The Annex: to the Temp, watch it, walk off slower than
//             it, stand still. The Hanging Ward (floor 6): out of the first house and over a walkway, a sprint out of doors (which
//             the Rigger hears), walk on, stand still. The Reactor (floor 7): to one of the four while the lights hold (the clip starts
//             --lead seconds, 14, before they fail), stay, back away, stand still, and once down crawl off and look round. Other floors: as the Annex.
//             --flee=1: on the Ward, once he rears, the player runs the way that leads farthest from him.
//             --pair=1: a Clinic with two Orderlies (--floor=8): once the player stands and looks at the first it looks round for
//             the second, back at the first, and runs for the lift (AV4). --still=1: it never turns to the second, and stands with
//             a fixed view at the end; <name>.trace.json: 12 rows a second, who stands where, how far, degrees right of the view, what sounds.
//             --run=1: goes to where the resident stands at a sprint, not a walk (AV7A).
//             --skip=<s>: the clip starts that long after the doors open (a long walk there is not filmed).
//             The json also has `heard` and `seen` (which sound or figure, how far), `scripted` (what the player did and when).
//   calm      NERVE3: the Clinic alone: up to the Orderly with little Nerve until SHAKEN, away at a sprint, a pause until it has come
//             back (Tab held for four seconds of it), and on again. The Orderly is kept far off during the pause (`residentto`).
//   sign      AX1: the Annex's required job done by one player alone (tools/sign_job.mjs), by the blotter
//   ring      RT1: the Arboretum's required job (floor 5) done by one player alone (tools/ring_job.mjs), the Groundskeeper awake: by the
//             old paint, a strike, off the place, back to the gauge, the tag. --until=1: only to the first gauge. --stays=1: it waits at the first
//             trunk for the needle. --parked=1: he is kept far off. --wrong=1: the tag is tried on a sound trunk first.
//             --returns=1 (with --parked=1 --until=2): each return heard from some metres off, the gauge read after it, no tag hung.
//   address   WA1: the Hanging Ward's required job (floor 6) done by one player alone (tools/address_job.mjs) from the lift to the
//             call button. --until=1: only to the first exchange and through its crank. --flee=1: once the Rigger's line loads the player
//             lets go and runs, and comes back when he is gone. --toy=<m>: with a wind-up toy in the hand from the start, set down
//             <m> metres short of the first exchange; --dud=1: the toy stays in the hand, the same stop is made (DF6).
//   light     BL1: the Reactor's required job from its second visit on (--floor=14), by one player alone (tools/light_job.mjs). The clip
//             starts --lead seconds before the lights fail. --only=1: as far as the first lever. --tour=1: only the views, for stills.
//             --ahead=1: a crewmate at the lever between C and B sends the light ahead and backs away from who gets up in it.
//             --careful=1: a person alone who takes care: creeps, keeps away from those it knows of, waits (--seconds=400).
//             --tail=<s>: when the job is not ok because of a catch, the film goes on <s> seconds past the contact (the player's
//             status leaves ok) with the player doing nothing, and <name>.trace.json has 10 rows a second from 8 s before it.
//             --left=1: the player stays in the section behind while the light is sent to A, and crosses to it.
//   beds      BC1: the Clinic's required job done by one player (tools/bed_job.mjs): the register, the bands, both patients
//             that spring up (the first is let hit, from the second the player steps back), the false bed voided. As long as
//             that takes, --seconds at the most. A picture's time of each step is in the .json (events).
//   --bots=<n>: AV7V: that many crewmates played by the game, on any route (a player who is out then watches them).
//             --straight=1: route sign goes to the cold second desk before the blotter.
//             --count=1: route piece brings a count on by a sprint on its way, and hides through it; =2: on the way back, with the piece in hand.
//             --arrows=1: and it goes by the old arrows on the carpet (sim/former_marks.gd).
//             --panel=1: first the call panel, and a call it refuses for the job.
// Writes <out>/<name>.mp4 (H.264 + AAC) and <out>/<name>.json (what was filmed and when things happened, seconds into
// the clip). Needs ffmpeg and ffprobe. Prints `film: N passed, M failed`. The game is always stopped.
import { spawn, spawnSync } from 'node:child_process';
import { connect } from 'node:net';
import { existsSync, mkdirSync, rmSync, writeFileSync } from 'node:fs';
import { resolve, join } from 'node:path';
import { doBedCount } from './bed_job.mjs';
import { doSignatures } from './sign_job.mjs';
import { doPiece } from './piece_job.mjs';
import { doRingTest } from './ring_job.mjs';
import { doCallLine } from './address_job.mjs';
import { doBorrowedLight } from './light_job.mjs';
import { fileURLToPath } from 'node:url';

const FPS = 24;
const project = fileURLToPath(new URL('..', import.meta.url));
const exe = process.argv[2];
const arg = (k, d) => { const a = process.argv.find((x) => x.startsWith(`--${k}=`)); return a ? a.slice(k.length + 3) : d; };
const headless = process.argv.some((x) => x === '--headless' || x === '--headless=1');
const route = arg('route', 'approach');
const floor = route === 'prison' ? 0 : Number(arg('floor', '1'));
const seed = arg('seed', '1');
let seconds = Number(arg('seconds', route === 'beds' || route === 'sign' || route === 'piece' || route === 'ring' || route === 'address' || route === 'light' ? '150' : route === 'calm' ? '75' : '40'));
const res = arg('res', '1280x720');
const port = Number(arg('port', '4970'));
const out = resolve(arg('out', 'film-out'));
const name = arg('name', `f${floor}-${route}-${seed}`);
const bots = Number(arg('bots', '0'));
const pace = arg('run', '0') === '1' ? 5 : 3;
const lead = Number(arg('lead', '14')), skip = Number(arg('skip', '0'));
const engineArgs = process.argv.filter((x) => x.startsWith('--engine-arg=')).map((x) => x.slice(13));
if (!exe || !['approach', 'lift', 'prison', 'meet', 'calm', 'beds', 'sign', 'piece', 'ring', 'address', 'light'].includes(route)) { console.log('usage: node godot/tools/film.mjs <exe> --floor=N --seed=N --out=<dir> --name=<clip> [--route=approach|lift|prison|meet|calm|beds|sign|piece|ring|address|light]'); process.exit(2); }
mkdirSync(out, { recursive: true });
const avi = join(out, `${name}.avi`), mp4 = join(out, `${name}.mp4`);
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
let passed = 0, failed = 0;
const check = (ok, what) => { if (ok) passed++; else { failed++; console.log(`  FAIL ${what}`); } return ok; };
const git = (...a) => spawnSync('git', a, { cwd: project, encoding: 'utf8' }).stdout?.trim() ?? '';
const revision = git('rev-parse', '--short', 'HEAD') + (git('status', '--porcelain', '--untracked-files=no', '--', '.') ? ' + uncommitted changes' : '');

const args = [...(/godot.*\.exe$|godot[^/\\]*$/i.test(exe) ? ['--path', project] : []),
  ...(headless ? ['--headless'] : ['--windowed', '--resolution', res, '--position', '40,40', '--write-movie', avi]),
  '--fixed-fps', String(FPS), ...engineArgs, '--', `testport=${port}`, 'name=ANA', `seed=${seed}`, 'music=1', ...process.argv.filter((x) => x.startsWith('--game-arg=')).map((x) => x.slice(11)), ...(bots ? [`bots=${bots}`] : [])];
const game = spawn(exe, args, { stdio: ['ignore', 'pipe', 'pipe'] });
const log = [];
game.stdout.on('data', (b) => log.push(String(b))); game.stderr.on('data', (b) => log.push(String(b)));
let exited = false;
const gone = new Promise((r) => { game.on('exit', () => { exited = true; r(); }); game.on('error', (e) => { log.push(String(e)); exited = true; r(); }); });
process.on('SIGINT', () => { game.kill(); process.exit(1); });

const events = {};
let start = 0, end = 0, frame = 0, place = '', depth = null, quality = '', renderer = '';
const first = {}, scripted = [];
let inPicture = 0;
try {
  let sock = null;
  for (let i = 0; i < 300 && !sock && !exited; i++) { sock = await new Promise((r) => { const s = connect(port, '127.0.0.1', () => r(s)); s.on('error', () => r(null)); }); if (!sock) await sleep(100); }
  if (!sock) throw new Error('no test channel');
  let buf = ''; const waiting = [];
  sock.on('data', (d) => { buf += d; let i; while ((i = buf.indexOf('\n')) >= 0) { const l = buf.slice(0, i); buf = buf.slice(i + 1); waiting.shift()?.(l); } });
  sock.on('error', () => {});
  // --tail: after the contact nothing that moves the player or the view is passed on.
  let hushed = false;
  const cmd = (c) => hushed && /^(move|walkto|use|look|face|standme|dangerstate) /.test(c) ? Promise.resolve('{}') : new Promise((r, no) => { const t = setTimeout(() => no(new Error(`no answer to ${c}`)), 60000); waiting.push((l) => { clearTimeout(t); r(l); }); sock.write(c + '\n'); });
  const json = async (c) => { try { return JSON.parse(await cmd(c)); } catch { return {}; } };
  const wait = async (n) => { frame = Number(await cmd(`wait ${n}`)); return frame; };
  if (!(await json(`film ${FPS}`)).fps) throw new Error('this build has no `film` on its test channel');
  await wait(2 * FPS);
  await cmd('ui playtest'); await wait(12);
  const asked = frame;
  await cmd(`ui ${floor}`);
  await cmd('click');
  let w = {};
  for (let i = 0; ; i++) {
    await wait(2);
    w = await json('where');
    if (w.place && w.built >= 0 && w.phase != null && w.phase !== 'arriving' && w.phase !== 'riding') break;
    if (i > 45 * FPS) throw new Error(`the doors never opened (screen ${w.screen}, phase ${w.phase})`);
  }
  // The Hanging Ward stands on another place's plan: this screen's own Ward names it.
  place = (await json('state')).rigger ? 'ward' : w.place; depth = w.depth;
  const stats = await json('stats');
  quality = stats.quality ?? '';
  renderer = stats.renderer ?? '';
  const open = frame;
  events.doors_open = open;
  start = route === 'lift' ? asked : Math.max(asked, open - 3 * FPS);
  end = start + Math.round(seconds * FPS);

  const plan = await json('plan');
  const cell = (v) => (Array.isArray(v) ? { level: v[0], x: v[1], y: v[2] } : v);
  let s = await json('state');
  let yaw = (s.client?.yaw ?? 0) * 180 / Math.PI, pitch = 0;
  const CELL = 2, landing = cell(plan.landing);
  let inside = null;
  const towards = (x, z) => Math.atan2(-(x - s.me.x), -(z - s.me.z)) * 180 / Math.PI;
  let aiming = false;
  const face = (perSecond) => { aiming = true; turnTo(towards(resident.x, resident.z), perSecond); };
  const turnTo = (goal, perSecond = 150) => { const d = ((goal - yaw + 540) % 360) - 180; const m = perSecond / FPS; yaw += Math.max(-m, Math.min(m, d * 0.25)); };
  const mark = (k) => { if (events[k] === undefined) events[k] = frame; };

  // ---- AV7G: the meeting. One step a frame; `see` is what the game's own `filmsees` says is in the picture and in the speakers.
  async function meet() {
    const ward = place === 'ward', reactor = place === 'reactor';
    let see = {}, late = {}, stage = '', stageAt = frame, path = [], leg = 0, before = null, spot = null, close = null, taken = 0, back = false, begun = false, crawls = 0;
    const trail = [], pair = arg('pair', '0') === '1', PAIR_NEAR = 12;
    const still = arg('still', '0') === '1', rows = [];
    let moved = null;
    const did = (what) => { stage = what; stageAt = frame; scripted.push({ f: frame, what }); };
    const age = () => (frame - stageAt) / FPS;
    const flat = (a, b) => Math.hypot(a.x - b.x, a.z - b.z);
    let goal = yaw, up = 0;
    const lookAt = (p, eyes = 0) => { goal = towards(p.x, p.z); up = eyes ? Math.atan2(p.y - eyes, Math.max(1, flat(p, s.me))) * 180 / Math.PI : 0; };
    /** Walk the Ward along `path` whichever way the player looks; true once there. */
    const along = async (sprint, speed = 1) => {
      while (leg < path.length - 1 && flat(path[leg], s.me) < 0.3) leg++;
      const p = path[leg];
      if (!p || (leg === path.length - 1 && flat(p, s.me) < 0.35)) { await cmd('stopmove'); return true; }
      const dx = p.x - s.me.x, dz = p.z - s.me.z, n = Math.hypot(dx, dz) || 1, a = yaw * Math.PI / 180;
      await cmd(`move ${((-Math.sin(a) * dx - Math.cos(a) * dz) / n * speed).toFixed(3)} ${((Math.cos(a) * dx - Math.sin(a) * dz) / n * speed).toFixed(3)} ${sprint ? 1 : 0} 0`);
      return false;
    };
    const ahead = () => path[Math.min(leg + 4, path.length - 1)];
    const wayTo = async (p, radius = 0.45) => { path = (await json(`wardroute ${p.x} ${p.z} ${radius}`)); path = (Array.isArray(path) ? path : []).map((q) => ({ x: q[0], y: q[1], z: q[2] })); leg = 0; return path.length > 0; };
    const walkTo = async (level, x, z, speed) => (await json(`walkto ${level} ${Math.floor(x / CELL)} ${Math.floor(z / CELL)} ${speed}${speed >= 5 ? ' sprint' : ''}`)).ok === true;
    const figure = () => { const f = [...(see.figures ?? [])].sort((a, b) => a.d - b.d); return f.find((q) => q.inFrame && q.clear) ?? f.find((q) => q.clear) ?? f[0] ?? null; };
    const pos = (f) => ({ x: f.at[0], y: f.at[1], z: f.at[2] });
    const eye = () => (s.me.y ?? 0) + (s.me.eye ?? 1.6);
    /** The clip starts on this frame: what was seen and heard before is not in it (what the player did keeps its negative times). */
    const beginHere = () => {
      begun = true; start = frame; end = start + Math.round(seconds * FPS); inPicture = 0; close = null;
      for (const k of Object.keys(first)) delete first[k];
      for (const k of Object.keys(events)) if (k !== 'doors_open') delete events[k];
    };
    const wayBack = () => { path = trail.map((p) => ({ ...p })).reverse(); leg = 0; };
    if (reactor || skip > 0) end = open + 100 * FPS;   // set when the clip starts
    did('stands in the lift');
    while (frame < end) {
      await wait(1);
      // The Reactor's every frame: the script's own `look` in the frame of the catch would undo the view the game gives.
      if (frame % 2 === 0 || reactor) { s = await json('state'); see = await json('filmsees'); if (ward) see.figures = (see.figures ?? []).filter((f) => f.who === 'rigger'); }
      if (!s.me) continue;
      if (pair && frame % 2 === 0) rows.push({ f: frame, stage, yaw: +yaw.toFixed(1), me: [s.me.x, s.me.y, s.me.z],
        figures: (see.figures ?? []).map((q) => ({ who: q.who, at: q.at, d: q.d, inFrame: q.inFrame, clear: q.clear, right: +((((yaw - towards(q.at[0], q.at[2])) % 360) + 540) % 360 - 180).toFixed(0) })), heard: see.heard ?? [] });
      if (skip > 0 && !begun && frame >= open + skip * FPS) beginHere();
      if (!trail.length || flat(trail.at(-1), s.me) > 0.4) trail.push({ x: s.me.x, y: s.me.y ?? 0, z: s.me.z });
      if (frame % 6 === 0 && (ward || reactor)) late = await json('late');
      const near = figure();
      for (const h of see.heard ?? []) if (!first.heard && (!reactor || late.reactor?.power === 1)) { mark('resident_first_heard'); first.heard = { sound: h.name, metres: h.d, db: h.db }; }
      const shown = near && near.inFrame && near.clear ? near : null;
      if (shown && shown.d < (ward ? 30 : 20) && !first.seen) { mark('resident_first_in_picture'); first.seen = { who: shown.who, metres: shown.d }; }
      if (shown && shown.d < (ward ? 30 : 20)) inPicture++;
      if (shown && (close === null || shown.d < close)) { close = shown.d; first.nearest_in_picture = { who: shown.who, metres: shown.d, f: frame }; }
      if (!taken && (s.client?.caught || (s.me.status && s.me.status !== 'ok'))) { taken = frame; mark('caught'); did('caught: no more input'); await cmd('stopwalk'); await cmd('stopmove'); }
      for (const e of late.events ?? []) if (/^ward_(line_loaded|chase|weight|rear|contact|hung)$|^power(Hold|Cut)$|^stationStir$|^bodyStands$/.test(e.type)) mark(e.type);
      if (headless && frame % FPS === 0) log.push(`TRACE ${((frame - open) / FPS).toFixed(0)} ${stage} me ${s.me.x?.toFixed(1)},${s.me.y?.toFixed(1)},${s.me.z?.toFixed(1)} L${s.me.level} ${s.me.status} yaw ${yaw.toFixed(0)} o ${s.orderly?.mode} both ${pair ? JSON.stringify((see.figures ?? []).map((f) => [f.who, f.at.map(Math.round), f.d, f.inFrame, f.clear])) : ''} fig ${JSON.stringify(near && [near.who, near.at.map((v) => +v.toFixed(1)), near.d, near.inFrame, near.clear])} heard ${JSON.stringify((see.heard ?? []).map((h) => [h.name, h.d, h.db]))} enc ${late.ward?.encounter} hold ${late.reactor?.holdLeft?.toFixed?.(1)}\n`);
      if (taken && reactor) {
        // AV7V: the view is left to the game first, then the player crawls, then looks round: what being down is like.
        const down = (frame - taken) / FPS;
        if (down < 4.5) { yaw = goal = (s.client?.yaw ?? 0) * 180 / Math.PI; pitch = up = (s.client?.pitch ?? 0) * 180 / Math.PI; }
        if (down >= 2.5 && stage.startsWith('caught')) { did('crawls the way the view shows'); await cmd('move 1 0 0 0'); }
        if (down >= 4.5) { if (stage.startsWith('crawls')) did('looks round, crawling'); goal = yaw + 6; }
        if (down < 4.5) continue;
      } else if (taken) { if (near) lookAt(pos(near), eye()); }
      else if (stage === 'stands in the lift') { if (age() >= 2) did('walks out of the lift'); }
      else if (ward) await wardStep(near);
      else await hallStep(near);
      turnTo(goal, 170);
      pitch += (Math.max(-60, Math.min(60, up)) - pitch) * 0.15;
      await cmd(`look ${yaw.toFixed(3)} ${pitch.toFixed(3)}`);
    }
    if (pair) writeFileSync(join(out, `${name}.trace.json`), JSON.stringify(rows.filter((q) => q.f >= start).map(({ f, ...q }) => ({ t: +((f - start) / FPS).toFixed(2), ...q }))));

    /** The Annex and the Reactor: floors with a plan (the game's own auto-walk, looking where the player likes). */
    async function hallStep(near) {
      const land = { x: (landing.x + 0.5) * CELL, z: (landing.y + 0.5) * CELL };
      if (!stage.startsWith('backs') && before && flat(before, s.me) > 0.04) { if (!near || !near.clear || near.d > 14) { goal = Math.atan2(-(s.me.x - before.x), -(s.me.z - before.z)) * 180 / Math.PI; up = 0; } }
      before = { x: s.me.x, z: s.me.z };
      const inSight = near && near.clear && near.d < 14;
      if (stage === 'walks out of the lift') {
        if (reactor) {
          late = late.station ? late : await json('late');
          const b = (late.station?.bodies ?? []).find((q) => q.seat === 1) ?? late.station?.bodies?.[0];
          const at = b && (Array.isArray(b.at) ? { x: b.at[0], z: b.at[2] } : b.at);
          spot = at && { ...at, level: 0 };
        } else spot = s.orderly?.x !== undefined ? { x: s.orderly.x, z: s.orderly.z, level: s.orderly.level ?? 0 } : null;
        if (!spot) return;
        if (await walkTo(spot.level, spot.x, spot.z, pace)) { await cmd('stopmove'); did(reactor ? 'walks to one of the four' : 'walks to where the resident stands'); }
        else { goal = towards(land.x, land.z); await cmd('move 1 0 0 0'); }
      } else if (stage === 'walks to one of the four') {
        if (inSight) lookAt(pos(near), eye());
        // The lights hold 45 s once a player is in the hall: wait them out there, and start the clip shortly before they fail.
        if (late.reactor?.holdLeft > lead && !begun) { await cmd('stopwalk'); did('waits in the hall while the lights hold'); }
        if (flat(spot, s.me) < 2.8) { await cmd('stopwalk'); did('stands and looks at the body on the floor'); }
      } else if (stage === 'waits in the hall while the lights hold') {
        if (inSight) lookAt(pos(near), eye());
        if (late.reactor?.holdLeft <= lead) {
          beginHere();
          await walkTo(spot.level, spot.x, spot.z, 1.6);
          did('walks to one of the four');
        }
      } else if (stage === 'stands and looks at the body on the floor') {
        lookAt({ ...spot, y: 0.3 }, eye());
        if (!crawls && near && /crawling/.test(near.who)) crawls = frame;
        if (near && /standing|pursuing/.test(near.who) || crawls && frame > crawls + 3.7 * FPS) { did('backs off the way it came, looking back'); await cmd('stopwalk'); wayBack(); }
      } else if (stage === 'walks to where the resident stands') {
        // Asked again once a second: the resident may have come out to meet the player.
        if (frame % FPS === 0 && s.orderly?.x !== undefined) await walkTo(s.orderly.level ?? 0, s.orderly.x, s.orderly.z, pace);
        if (inSight) lookAt(pos(near), eye());
        if (inSight && near.inFrame && near.d < 11) { await cmd('stopwalk'); did('stops and watches it come'); }
      } else if (stage === 'stops and watches it come') {
        if (near) lookAt(pos(near), eye());
        if (near && near.d < 5.5 || age() > 6) { did('backs off the way it came, looking back'); await cmd('stopwalk'); wayBack(); }
      } else if (stage === 'backs off the way it came, looking back') {
        await along(false, 0.67);
        if (!(near && near.clear && (reactor || age() % 3.5 >= 0.9))) { const p = ahead(); if (p) goal = towards(p.x, p.z); up = 0; }
        if (near && near.clear && (reactor || age() % 3.5 >= 0.9)) lookAt(pos(near), eye());
        if (age() > 6) { await cmd('stopmove'); did('stands still and looks at it'); }
      } else if (pair) await pairStep();
      else if (near) lookAt(pos(near), eye());
    }

    /** --pair=1, from the moment the player stands and looks at the first of two Orderlies: the second is looked for once it is near
     *  (or after 14 s), the first is looked at again, and the player runs for the lift with one look over the shoulder. */
    async function pairStep() {
      const one = (see.figures ?? []).find((f) => f.who === 'orderly'), two = (see.figures ?? []).find((f) => f.who === 'orderly 2');
      const next = { 'stands still and looks at it': [two && two.d < PAIR_NEAR && age() > 2.5 || age() > 14, 'looks round for the second'],
        'looks round for the second': [age() > 1.2, 'looks back at the first'],
        'looks back at the first': [age() > 1, 'runs from both'] }[stage];
      if (stage === 'looks round for the second' && !still) { if (two) lookAt(pos(two), eye()); }
      else if (stage === 'runs from both') {
        // Towards the lift by the game's own way; a look over the shoulder on it.
        if (moved && flat(moved, s.me) > 0.04) { goal = Math.atan2(-(s.me.x - moved.x), -(s.me.z - moved.z)) * 180 / Math.PI; up = 0; }
        moved = { x: s.me.x, z: s.me.z };
        if (age() > 2.4 && age() < 3.4 && one) lookAt(pos(one), eye());
        if (age() > 7) { await cmd('stopwalk'); did('stands and looks for them'); }
      } else if (stage === 'stands and looks for them' && still) { if (one && age() < 1.5) lookAt(pos(one), eye()); }
      else if (stage === 'stands and looks for them') { const f = age() % 4 < 2 ? one : two; if (f) lookAt(pos(f), eye()); }
      else if (one) lookAt(pos(one), eye());
      if (next && next[0]) { if (next[1] === 'runs from both') await walkTo(landing.level ?? 0, (landing.x + 0.5) * CELL, (landing.y + 0.5) * CELL, 6); did(next[1]); }
    }

    /** The Hanging Ward: out of the first house, on to a walkway, heard there, and what comes. */
    async function wardStep(near) {
      if (stage === 'walks out of the lift') {
        if (!spot) {
          const paths = ((await json('wardat')).bridges ?? []).map((b) => ({ kind: b.kind, path: b.path.map((q) => ({ x: q[0], y: q[1], z: q[2] })) }));
          const homes = late.wardModel?.layoutHouses ?? [];
          if (!homes.length) return;
          const far = (p) => Math.hypot(p.x - homes[0].x, p.z - homes[0].y);
          // The walkway that leaves the first house, its near end first.
          const mine = paths.map((b) => (far(b.path[0]) < far(b.path.at(-1)) ? b.path : [...b.path].reverse())).sort((a, b) => far(a[0]) - far(b[0]));
          const pick = mine[Number(arg('walkway', '0'))];
          if (headless) log.push(`TRACE walkways ${JSON.stringify(mine.slice(0, 4).map((b) => [b[0], b.at(-1)]))} homes ${JSON.stringify(homes.map((h) => [h.x, h.y, h.z]))}\n`);
          spot = { near: pick[0], far: pick.at(-1) };
        }
        if (path.length === 0 || age() > 3 && frame % (2 * FPS) === 0) { if (!(await wayTo(spot.near))) return; }
        if (path.length) did('walks through the first house to the walkway');
      } else if (stage === 'walks through the first house to the walkway') {
        const p = ahead(); if (p) goal = towards(p.x, p.z);
        if (await along(false)) { await wayTo(spot.far); did('stands at the walkway and looks down'); }
      } else if (stage === 'stands at the walkway and looks down') {
        goal = towards(spot.far.x, spot.far.z); up = age() < 2.5 ? -35 : 0;
        if (age() >= 3.5) did('sprints along the walkway (loud, out of doors)');
      } else if (stage === 'sprints along the walkway (loud, out of doors)') {
        const p = ahead(); if (p) goal = towards(p.x, p.z);
        const there = await along(Math.abs(((goal - yaw + 540) % 360) - 180) < 25);
        if (there || age() > 3.2) did('walks to and fro on the walkway, looking for what is coming');
      } else if (stage === 'walks to and fro on the walkway, looking for what is coming') {
        const p = ahead();
        if (near && near.d < 40) lookAt(pos(near), eye()); else if (p) { goal = towards(p.x, p.z); up = 0; }
        if (await along(false, 0.6)) { back = !back; await wayTo(back ? spot.near : spot.far); }
        if (events.ward_rear !== undefined) {
          await cmd('stopmove');
          if (arg('flee', '0') !== '1') did('stands still and looks at it');
          else {
            // Of the ways to the walkways' ends, the one that has the player farthest from him 5 m along it.
            const from = near ? pos(near) : spot.near;
            let best = null;
            for (const b of (await json('wardat')).bridges ?? []) for (const q of [b.path[0], b.path.at(-1)]) {
              if (!(await wayTo({ x: q[0], y: q[1], z: q[2] }))) continue;
              let gone = 0, i = 0;
              while (i < path.length - 1 && gone < 5) { gone += flat(path[i], path[i + 1]); i++; }
              const off = Math.hypot(path[i].x - from.x, path[i].y - from.y, path[i].z - from.z);
              if (!best || off > best.off) best = { off, path };
            }
            if (best) { path = best.path; leg = 0; }
            did('sees him rear and runs');
          }
        }
      } else if (stage === 'sees him rear and runs') {
        // --flee=1 (AV7C): a third of a second to understand it, then the way chosen above, looking where it runs.
        // From 0.8 s on it looks back over its shoulder: his arm goes out 1.5 s after he rears.
        const p = ahead(); if (p) goal = towards(p.x, p.z);
        up = 0;
        if (near && age() > 0.8) lookAt(pos(near), eye());
        if (age() > 0.35 && (await along(true) || age() > 4)) { await cmd('stopmove'); did('looks back at it'); }
      } else if (near) lookAt(pos(near), eye());
    }
  }

  let stage = 'stand', stageAt = frame, last = null, heading = yaw, resident = null;
  const go = (k) => { stage = k; stageAt = frame; mark(`route_${k}`); };

  if (route === 'beds' || route === 'sign' || route === 'piece' || route === 'ring' || route === 'address' || route === 'light') {
    const over = new Error('over');
    // --tail=<s> (route light): watch every frame for the contact, and keep the trace.
    const tail = route === 'light' && arg('tail', null) !== null ? Number(arg('tail', '0')) : null;
    const rows = [];
    let contact = null, lastRow = -1, lit = null;
    const watch = async () => {
      const q = await json('state');
      if (!q.me) return;
      if (contact === null && q.me.status && q.me.status !== 'ok') {
        contact = frame; hushed = true; events.contact = frame;
        for (const c of ['stopwalk', 'stopmove']) await cmd(c);
        await json('use -');
        hushed = false; await cmd('use -'); hushed = true;
        end = Math.max(end, contact + Math.ceil((tail + 2) * FPS));
      }
      const row = Math.floor(frame * 10 / FPS);
      if (row === lastRow) return;
      lastRow = row;
      const l = await json('late'), see = await json('filmsees'), ds = await json('dangers');
      const now_lit = Array.isArray(ds) ? ds.filter((r) => r.kind === 'borrowed_light').sort((a, b) => b.since - a.since)[0]?.state : undefined;
      if (now_lit !== lit) { if (lit !== null && now_lit !== undefined) events[`light_${now_lit}`] = frame; lit = now_lit; }
      const two = (v) => Math.round(v * 100) / 100;
      rows.push({ f: frame, light: now_lit, power: l.reactor?.power, me: { x: two(q.me.x), z: two(q.me.z), gait: q.me.gait, status: q.me.status },
        four: (l.reactor?.crew ?? []).map((b, i) => {
          const seen = (see.figures ?? []).find((g) => g.who.startsWith(`seat ${i + 1}:`));
          return { seat: i + 1, x: two(b[0]), z: two(b[2]), phase: b[5], runs: b[5] === 'zombie_run', metres: two(Math.hypot(b[0] - q.me.x, b[2] - q.me.z)), ...(seen ? { clear: seen.clear } : {}) };
        }) });
    };
    const tick = async (n = 1) => { for (let i = 0; i < n; i++) { if (frame >= end) throw over; await wait(1); if (tail !== null) await watch(); } };
    let me = null;
    // The look goes to a point as a player's does, over a third of a second, never at once.
    const turn = async (l) => {
      me = (await json('state')).me;
      const goal = Math.atan2(-(l.x - me.x), -(l.z - me.z)) * 180 / Math.PI, up = Math.atan2(l.y - ((me.y ?? 0) + (me.eye ?? 1.6)), Math.max(0.2, Math.hypot(l.x - me.x, l.z - me.z))) * 180 / Math.PI;
      yaw = ((await json('state')).client?.yaw ?? 0) * 180 / Math.PI;
      for (let i = 0; i < 10; i++) { yaw += (((goal - yaw + 540) % 360) - 180) * 0.35; pitch += (up - pitch) * 0.35; await cmd(`look ${yaw.toFixed(3)} ${pitch.toFixed(3)}`); await tick(); }
      await cmd(`look ${goal.toFixed(3)} ${up.toFixed(3)}`);
    };
    // The look follows the way walked, over a moment, a little down as somebody looks who watches the floor for marks.
    const along = async (dx, dz, down = route === 'sign' ? -13 : -4) => {
      yaw += (((Math.atan2(-dx, -dz) * 180 / Math.PI - yaw + 540) % 360) - 180) * 0.3; pitch += (down - pitch) * 0.25;
      await cmd(`look ${yaw.toFixed(3)} ${pitch.toFixed(3)}`);
    };
    const gaze = async (l) => { await turn(l); await tick(14); };
    let stirred = 0;
    const seen = {};
    const at = async (what, r) => {
      seen[what] = (seen[what] ?? 0) + 1;
      mark(`${what}_${seen[what]}${what === 'register' || route !== 'beds' ? '' : `_bed${r.n[0]}`}`);
      if (what === 'cut' && route === 'light') { start = Math.max(start, frame - Math.round(lead * FPS)); end = start + Math.round(seconds * FPS); }
      if (what === 'stir') { stirred++; return stirred === 1 ? 'stay' : ''; }
      await tick({ register: 12, read: 60, curtain: 24, open: 30, band: 48, swipe: 40, chart: 30, done: 60, one: 24, signed: 20, blotter: 8, cold: 48, wet: 8, warm: 6, track: 48, fell: 6, flap: 60, elbow: 36, taken: 24, fitted: 24, hidden: 12, over: 12, tag: 20, struck: 4, back: 6, hung: 60, ...(route === 'ring' ? { fell: 60 } : {}),
        ...(route === 'light' ? { taken: 6, sign: 24, lever: 10, sent: arg('only', '0') === '1' ? 150 : 40, panel: 14, view_a: 96, view_b: 96, view_c: 96 } : {}) }[what] ?? 0);
      return '';
    };
    try {
      await cmd('move 1 0 0 0'); await tick(30); await cmd('stopmove');
      if (Number(arg('toy', '0'))) { const g = await cmd('giveme toy'); check(JSON.parse(g).ok, `a toy is in the hand: ${g}`); await tick(6); };
      if (arg('panel', '0') === '1') {
        // First the call panel, and a call before the job is done: it names what is missing. The car has to have left.
        let q = await json('state');
        for (let i = 0; i < 25 * 12 && q.phase !== 'away'; i++) { await tick(2); q = await json('state'); }
        if (route === 'address') {
          // The Ward's button is in a house far off: stood at it for the check, and back out of the lift for the job.
          const l = (await json('dangers')).find((r) => r.line)?.line.at(-1).at(-1);
          const from = (await json('state')).me;
          await cmd(`wardat ${l[0]} ${(l[1] - 1.22).toFixed(2)} ${l[2]}`); await tick(8);
          await cmd('call'); mark('panel_refused'); await tick(30);
          q = await json('state');
          check(String(q.quota?.view?.lastFlash ?? '').includes('CALL LINE') || /CALL LINE/.test(JSON.stringify(q.quota ?? {})), `the call is refused for the job: ${JSON.stringify(q.quota)}`);
          await cmd(`wardat ${from.x} ${from.y} ${from.z}`); await tick(12);
        } else {
        await cmd(`teleport ${plan.landing.level} ${plan.landing.x} ${plan.landing.y}`); await tick(8);
        q = await json('state');
        if (q.quota?.at) {
          // In front of it, as somebody who presses it stands: out from the wall the doors are in.
          const nx = q.me.x - plan.car.doorX, nz = q.me.z - plan.car.doorZ, n = Math.hypot(nx, nz) || 1;
          await cmd(`standme ${(q.quota.at[0] + nx / n * 1.1).toFixed(2)} ${(q.quota.at[2] + nz / n * 1.1).toFixed(2)} ${plan.landing.level}`); await tick(4);
        }
        if (q.quota?.at) await turn({ x: q.quota.at[0], y: q.quota.at[1], z: q.quota.at[2] });
        await tick(24); mark('panel'); await tick(30);
        await cmd('call'); mark('panel_refused'); await tick(60);
        q = await json('state');
        check(String(q.quota?.view?.lastFlash ?? '').includes({ sign: 'TWO SIGNATURES', piece: 'MISSING PIECE', ring: 'RING TEST', address: 'CALL LINE', light: 'NO POWER' }[route] ?? 'BED COUNT'), `the call is refused for the job: "${q.quota?.view?.lastFlash}"`);
        }
      }
      const got = await ({ sign: doSignatures, piece: doPiece, ring: doRingTest, address: doCallLine, light: doBorrowedLight }[route] ?? doBedCount)(cmd, (ms) => tick(Math.max(1, Math.round(ms * FPS / 1000))), { pace: 3, only: arg('only', '0') === '1', left: arg('left', '0') === '1', tour: arg('tour', '0') === '1', ahead: arg('ahead', '0') === '1', careful: arg('careful', '0') === '1', count: { 1: true, 2: 'taken' }[arg('count', '0')] ?? false, straight: arg('straight', '0') === '1', arrows: arg('arrows', '0') === '1', until: Number(arg('until', '0')), stays: arg('stays', '0') === '1', returns: arg('returns', '0') === '1', parked: arg('parked', '0') === '1', wrong: arg('wrong', '0') === '1', flee: arg('flee', '0') === '1', sprint: arg('sprint', '0') === '1', unwired: arg('unwired', '0') === '1', toy: Number(arg('toy', '0')), dud: arg('dud', '0') === '1', look: async (y, p) => { yaw = y; pitch = p; await cmd(`look ${y.toFixed(3)} ${p.toFixed(3)}`); }, gaze, along, plan, at, turn, now: () => frame * 1000 / FPS, log: (l) => log.push(`TRACE ${l}\n`) });
      check(got.ok, `the job: ${JSON.stringify(got)}`);
      events.told = got;
      if (route === 'address' && Number(arg('toy', '0'))) await tick(7 * FPS);
      if (tail !== null && !got.ok && (contact !== null || got.why?.startsWith('caught'))) {
        // The script has given up: the player does nothing, and the film goes on.
        await cmd('stopwalk'); await cmd('stopmove'); await cmd('use -');
        hushed = true;
        for (let i = 0; i < 5 * FPS && contact === null; i++) await tick();
        if (contact !== null) {
          // To a whole second of the clip, for its length is cut to whole seconds below.
          const until = start + Math.ceil((contact + tail * FPS - start) / FPS) * FPS;
          end = Math.max(end, until);
          while (frame < until) await tick();
        }
      }
    } catch (e) { if (e !== over) throw e; check(false, `the job was not over in ${seconds} s`); }
    seconds = contact !== null ? Math.floor((frame - start) / FPS) : Math.min(seconds, Math.floor((frame - start) / FPS));
    end = frame;
    if (tail !== null) {
      const t = (f) => Math.round((f - start) / FPS * 100) / 100;
      writeFileSync(join(out, `${name}.trace.json`), JSON.stringify({
        film_times: 'seconds into the clip', contact: contact === null ? null : t(contact), end: t(frame),
        not_told_by_the_channel: 'the mode of each of the four and whom it hunts; `runs` is its running clip (hunting somebody, or running to a place)',
        clear: "from the player's own camera to the figure (left out where the figure is not drawn); after the contact the camera is the catch's",
        rows: rows.filter((r) => contact === null || r.f >= contact - 8 * FPS).map(({ f, ...r }) => ({ t: t(f), ...r })),
      }, null, 1));
    }
  }
  if (route === 'meet') await meet();
  while (route !== 'meet' && frame < end) {
    await wait(1);
    if (frame % 3 === 0) {
      s = await json('state');
      const o = s.orderly ?? {};
      // The wheels as this screen's speakers have them (the Orderly's approach loop), not what the rules could say.
      const loops = (await json('sfx state')).loops ?? {};
      if (loops.approach?.playing) mark('resident_first_heard');
      if (headless && frame % FPS === 0) log.push(`TRACE ${((frame - open) / FPS).toFixed(0)} ${stage} me ${s.me?.x?.toFixed(1)},${s.me?.z?.toFixed(1)} L${s.me?.level} ${s.me?.status} o ${o.x?.toFixed(1)},${o.z?.toFixed(1)} L${o.level} d ${o.distance?.toFixed?.(1)} ${o.mode} vis ${o.visible} drawn ${o.drawn} see ${o.seeing} sq ${JSON.stringify(o.squeak)} moving ${o.moving} held ${o.held} pose ${JSON.stringify(o.pose)} loops ${JSON.stringify(loops.approach)} eye ${s.me?.y},${s.me?.eye}\n`);
      const at = o.x !== undefined ? o : null;
      resident = at ? { x: o.x, z: o.z, level: o.level ?? 0, seeing: !!o.seeing, y: o.pose?.y ?? (o.level ?? 0) * 3, distance: o.distance ?? Math.hypot(o.x - s.me.x, o.z - s.me.z) } : null;
      if (o.drawn && o.visible) mark('resident_drawn');
      if (o.seeing) mark('resident_first_seen');
      // The rules' "seen" is generous (a figure a floor up counts through its gallery): close and on this floor.
      if (o.seeing && o.level === s.me?.level && (o.distance ?? 99) < 10) mark('resident_close');
      if (s.client?.caught || (s.me?.status && s.me.status !== 'ok')) mark('caught');
      if (s.me && last && Math.hypot(s.me.x - last.x, s.me.z - last.z) > 0.05) heading = Math.atan2(-(s.me.x - last.x), -(s.me.z - last.z)) * 180 / Math.PI;
      if (s.me) last = { x: s.me.x, z: s.me.z };
    }
    aiming = false;
    const age = (frame - stageAt) / FPS, since = (frame - open) / FPS;
    if (route === 'approach' && s.me) {
      const r = resident;
      if (stage === 'stand') { if (age >= 2) go('approach'); }
      else if (stage === 'approach') {
        if ((frame - stageAt) % FPS === 1) {
          const to = r ? { level: r.level, x: Math.floor(r.x / CELL), y: Math.floor(r.z / CELL) } : cell(plan.entityStart);
          const got = await json(`walkto ${to.level} ${to.x} ${to.y} 3.0`);
          if (headless) log.push(`TRACE walkto ${JSON.stringify(to)} ${JSON.stringify(got)}\n`);
          // No path from inside the car: walk straight out to the landing first.
          if (got.ok !== inside) { inside = !!got.ok; await cmd(got.ok ? 'stopmove' : 'move 1 0 0 0'); }
        }
        if (!inside) heading = towards((landing.x + 0.5) * CELL, (landing.y + 0.5) * CELL);
        if (r && r.seeing) face(); else turnTo(heading);
        if ((r && r.seeing && r.level === s.me.level && r.distance < 10) || since > 18) { await cmd('stopwalk'); await cmd('stopmove'); go('watch'); }
      } else if (stage === 'watch') { if (r) face(); if (age >= 3) go('look_away'); }
      else if (stage === 'look_away') { if (r) turnTo(towards(r.x, r.z) + 180, 200); else turnTo(heading + 180); if (age >= 3) go('look_back'); }
      else if (stage === 'look_back') { if (r) face(200); if (age >= 3) { await cmd(`walkto ${landing.level} ${landing.x} ${landing.y} 2.0`); go('withdraw'); } }
      // Walking back: three seconds watching the way, two looking back (it only moves while nobody looks).
      else if (stage === 'withdraw') { if (r && age % 5 >= 3) face(220); else turnTo(heading, 220); }
    } else if (route === 'calm' && s.me) {
      const r = resident, n = await json('nerve'), mine = n.meter ?? [];
      const far = cell(plan.entityStart), park = () => cmd(`residentto ${far.level} ${(far.x + 0.5) * CELL} ${(far.y + 0.5) * CELL}`);
      if (n.arrow === -1) mark('arrow_falls');
      if (n.shaken) mark('shaken');
      if (stage === 'pause' && n.arrow === 1) mark('arrow_rises');
      if (stage === 'pause' && !n.shaken && events.shaken !== undefined) mark('calm_again');
      if (headless && frame % FPS === 0) log.push(`TRACE nerve ${mine[0]} arrow ${n.arrow} ${n.shaken ? 'SHAKEN' : ''} ${JSON.stringify(n.drawn)}\n`);
      if (stage === 'stand') { if (age >= 1.5) { await cmd('nerveset 31'); go('approach'); } }
      else if (stage === 'approach') {
        if ((frame - stageAt) % FPS === 1) {
          const to = r ? { level: r.level, x: Math.floor(r.x / CELL), y: Math.floor(r.z / CELL) } : far;
          const got = await json(`walkto ${to.level} ${to.x} ${to.y} 3.0`);
          if (got.ok !== inside) { inside = !!got.ok; await cmd(got.ok ? 'stopmove' : 'move 1 0 0 0'); }
        }
        if (!inside) heading = towards((landing.x + 0.5) * CELL, (landing.y + 0.5) * CELL);
        if (r && r.seeing) face(); else turnTo(heading);
        if ((r && r.level === s.me.level && r.distance < 6) || since > 30) { await cmd('stopwalk'); await cmd('stopmove'); go('close'); }
      } else if (stage === 'close') {
        if (r) face();
        if ((n.shaken && age >= 2) || age > 8) { await cmd(`walkto ${landing.level} ${landing.x} ${landing.y} 5 sprint`); go('escape'); }
      } else if (stage === 'escape') {
        turnTo(heading, 260);
        const home = Math.hypot(s.me.x - (landing.x + 0.5) * CELL, s.me.z - (landing.y + 0.5) * CELL);
        if ((home < 2 && age > 1.5) || age > 12) { await cmd('stopwalk'); await park(); go('pause'); }
      } else if (stage === 'pause') {
        if ((frame - stageAt) % (2 * FPS) === 0) await park();
        turnTo(heading + 25 * Math.sin(age * 0.7), 60);
        if (frame - stageAt === 7 * FPS) await cmd('display 1');
        if (frame - stageAt === 11 * FPS) await cmd('display 0');
        if ((events.calm_again !== undefined && age > 12) || age > 26) { await cmd(`walkto ${far.level} ${far.x} ${far.y} 5 sprint`); go('on_again'); }
      } else if (stage === 'on_again') {
        turnTo(heading, 260);
        if (age > 4) { await cmd('stopwalk'); seconds = Math.min(seconds, Math.floor((frame - start) / FPS)); end = frame; }
      }
    } else if (route === 'prison') {
      if (stage === 'stand') { if (age >= 2) { await cmd('move 1 0 0 0'); go('out'); } }
      else if (stage === 'out') { if (age >= 4) { await cmd('stopmove'); go('look'); } }
      else if (stage === 'look') { yaw += 45 / FPS; if (age >= 8) { await cmd(`walkto ${landing.level} ${landing.x} ${landing.y} 2.0`); go('back'); } }
      else if (stage === 'back') turnTo(heading);
    }
    // Eyes up or down to the resident's chest while facing it (the Clinic's gallery is a floor above).
    const eyeY = (s.me?.y ?? 0) + (s.me?.eye ?? 1.6);
    const up = aiming && resident ? Math.atan2(resident.y + 1.7 - eyeY, Math.max(1, Math.hypot(resident.x - s.me.x, resident.z - s.me.z))) * 180 / Math.PI : 0;
    pitch += (up - pitch) * 0.15;
    if (route !== 'lift') await cmd(`look ${yaw.toFixed(3)} ${pitch.toFixed(3)}`);
  }
  if (route === 'calm') {
    for (const k of ['shaken', 'arrow_falls', 'arrow_rises', 'calm_again', 'route_on_again']) check(events[k] !== undefined, `the route: no ${k}`);
    check(events.caught === undefined, 'nobody was caught on the way');
  }
  if (!check(depth === floor || (floor === 0 && !!place), `asked for floor ${floor}, saw ${place} depth ${depth}`)) events.wrong_floor = open;
  cmd('quit').catch(() => {});
  await Promise.race([gone, sleep(90000)]);
} catch (e) { check(false, String(e?.message ?? e)); }
finally {
  if (!exited) { game.kill(); await Promise.race([gone, sleep(5000)]); }
}

const text = log.join('');
const errs = text.split(/\r?\n/).filter((l) => /SCRIPT ERROR|null instance/i.test(l));
check(errs.length === 0, `script errors in the game's log: ${errs.slice(0, 4).join(' | ')}`);
const at = (f) => Math.round((f - start) / FPS * 100) / 100;
const { told = null, ...moments } = events;
const times = Object.fromEntries(Object.entries(moments).map(([k, f]) => [k, at(f)]));
const say = route === 'meet' ? { heard: first.heard ?? null, seen: first.seen ?? null, seconds_in_picture: Math.round(inPicture / FPS * 10) / 10, nearest_in_picture: first.nearest_in_picture ? { ...first.nearest_in_picture, f: undefined, at: at(first.nearest_in_picture.f) } : null, scripted: scripted.map((x) => ({ at: at(x.f), did: x.what })) } : {};
const info = { revision, floor, place, seed, route, resolution: res, light: quality, renderer, renderer_line: text.split(/\r?\n/).find((l) => / - Using Device/.test(l))?.trim() ?? null, engine_args: engineArgs, players: 1 + bots, seconds, fps: FPS, events: times, ...say, ...(told ? { told } : {}) };

if (!headless && end > start) {
  try {
    check(existsSync(avi), 'the engine wrote no movie');
    const enc = spawnSync('ffmpeg', ['-v', 'error', '-y', '-ss', String(start / FPS), '-i', avi, '-t', String(seconds), '-c:v', 'libx264', '-crf', '20', '-pix_fmt', 'yuv420p', '-c:a', 'aac', '-b:a', '192k', '-movflags', '+faststart', mp4], { encoding: 'utf8' });
    check(enc.status === 0, `ffmpeg: ${enc.stderr}`);
    const probe = spawnSync('ffprobe', ['-v', 'error', '-show_entries', 'stream=codec_type,codec_name,width,height:format=duration', '-of', 'json', mp4], { encoding: 'utf8' });
    const p = JSON.parse(probe.stdout || '{}');
    const video = p.streams?.find((x) => x.codec_type === 'video'), audio = p.streams?.find((x) => x.codec_type === 'audio');
    info.length = Number(p.format?.duration ?? 0);
    info.video = video ? `${video.codec_name} ${video.width}x${video.height}` : null;
    check(!!video && info.length >= seconds - 1, `the clip is ${info.length} s`);
    check(!!audio, 'the mp4 has no audio stream');
    const vol = spawnSync('ffmpeg', ['-v', 'info', '-i', mp4, '-vn', '-af', 'volumedetect', '-f', 'null', '-'], { encoding: 'utf8' }).stderr ?? '';
    info.audio_mean_db = Number(vol.match(/mean_volume: (-?[\d.]+)/)?.[1] ?? -999);
    info.audio_max_db = Number(vol.match(/max_volume: (-?[\d.]+)/)?.[1] ?? -999);
    check(info.audio_max_db > -50, `the sound is silent (max ${info.audio_max_db} dB)`);
  } finally { rmSync(avi, { force: true }); }
  writeFileSync(join(out, `${name}.json`), JSON.stringify(info, null, 1));
}
writeFileSync(join(out, `${name}.log`), text);
console.log(JSON.stringify(info));
console.log(`film ${name}: ${passed} passed, ${failed} failed`);
process.exit(failed ? 1 : 0);
