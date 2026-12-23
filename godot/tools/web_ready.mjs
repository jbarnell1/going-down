// Gives the exported browser build its start-up helper (tools/web_ready_page.js), so starting a game does not freeze the
// page while the engine makes its graphics programs one by one. Run by `npm run godot:export` after the web export, before
// the files are compressed. It opens the build in headless Chromium on this PC's graphics card, goes to floors 1 to
// 5 (the ones a page can start on; the prison and the two deepest floors load as before, behind the stand-by card), notes
// each program the engine makes there, and writes export/web/ready.js and its line in index.html.
//   node godot/tools/web_ready.mjs [web dir] [--port=4487] [--floors=1,2,3,4,5] [--seed=ready]
// Without a browser or a real graphics card (the clean machine) the build is left as it was exported, and it says so.
import { spawn } from 'node:child_process';
import { readFileSync, rmSync, writeFileSync } from 'node:fs';
import { createRequire } from 'node:module';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const here = dirname(fileURLToPath(import.meta.url));
const flag = (k, d) => (process.argv.find((a) => a.startsWith(`--${k}=`)) ?? `--${k}=${d}`).slice(k.length + 3);
const TAG = '<script src="ready.js"></script>';

/** Lists of {v, f, bound, feedback}, one a floor -> each distinct line once, each shader as runs of them (first line, how many, ...), each
 *  program as shader numbers, as many times over as the floor that makes it most often does. The page puts them back together (web_ready_page.js). */
export function pack(floors) {
  const lines = new Map(), shaders = new Map(), programs = new Map();
  const line = (l) => { if (!lines.has(l)) lines.set(l, lines.size); return lines.get(l); };
  const shader = (s) => { if (!shaders.has(s)) shaders.set(s, [shaders.size, runs(s.split('\n').map(line))]); return shaders.get(s)[0]; };
  for (const list of floors) {
    const here = new Map();
    for (const p of list) {
      const k = JSON.stringify([p.v, p.f, p.bound, p.feedback]);
      here.set(k, (here.get(k) ?? 0) + 1);
      if (!programs.has(k)) programs.set(k, { row: [shader(p.v), shader(p.f), p.bound, p.feedback], times: 0 });
      programs.get(k).times = Math.max(programs.get(k).times, here.get(k));
    }
  }
  return { lines: [...lines.keys()], shaders: [...shaders.values()].map((s) => s[1]), programs: [...programs.values()].flatMap((p) => Array(p.times).fill(p.row)) };
}

/** [4, 5, 6, 2] -> [4, 3, 2, 1] */
function runs(ids) {
  const out = [];
  for (const i of ids) {
    if (out.length && out.at(-2) + out.at(-1) === i) out[out.length - 1]++;
    else out.push(i, 1);
  }
  return out;
}

/** The page file with the list in it. */
export const pageFile = (packed) => readFileSync(join(here, 'web_ready_page.js'), 'utf8').replace('/*PACK*/null', () => JSON.stringify(packed));

/** index.html with the helper's line before the engine's (once). */
export function withTag(html) {
  if (html.includes(TAG)) return html;
  const at = html.indexOf('<script src="index.js">');
  if (at < 0) throw new Error('index.html has no engine script line');
  return `${html.slice(0, at)}${TAG}\n\t\t${html.slice(at)}`;
}

function recorder() {
  const P = WebGL2RenderingContext.prototype;
  const src = new WeakMap(), type = new WeakMap(), part = new WeakMap();
  window.gdMade = [];
  const before = (k, f) => { const o = P[k]; P[k] = function (...a) { f(...a); return o.apply(this, a); }; };
  const of = (g) => { if (!part.has(g)) part.set(g, { v: null, f: null, bound: [], feedback: null }); return part.get(g); };
  const create = P.createShader;
  P.createShader = function (t) { const s = create.call(this, t); type.set(s, t); return s; };
  before('shaderSource', (s, t) => src.set(s, t));
  before('attachShader', (g, s) => { of(g)[type.get(s) === 35633 ? 'v' : 'f'] = src.get(s); });
  before('bindAttribLocation', (g, i, n) => of(g).bound.push([i, n]));
  before('transformFeedbackVaryings', (g, v, m) => { of(g).feedback = [[...v], m]; });
  before('linkProgram', (g) => window.gdMade.push({ ...of(g), early: !window.gdReady }));
}

async function main() {
  const dir = resolve(process.argv[2] && !process.argv[2].startsWith('--') ? process.argv[2] : join(here, '../export/web'));
  const index = join(dir, 'index.html');
  // From nothing each time: a list from an older build must not stay.
  rmSync(join(dir, 'ready.js'), { force: true });
  writeFileSync(index, readFileSync(index, 'utf8').replace(`${TAG}\n\t\t`, ''));
  let chromium;
  try { ({ chromium } = createRequire(import.meta.url)('playwright')); } catch { console.log('web_ready: no Playwright here: the browser build stays as exported'); return 0; }
  const port = Number(flag('port', '4487'));
  const srv = spawn(process.execPath, [join(here, 'serve.mjs'), dir, String(port)], { stdio: ['ignore', 'pipe', 'inherit'] });
  await new Promise((res) => { srv.stdout.on('data', (d) => { if (String(d).includes('serving')) res(); }); srv.on('exit', res); setTimeout(res, 5000); });
  const found = [];
  let browser;
  try {
    try {
      browser = await chromium.launch({ channel: process.env.GD_BROWSER_CHANNEL || undefined, headless: true, args: ['--use-angle=default', '--enable-gpu', '--ignore-gpu-blocklist'] });
    } catch (e) { console.log(`web_ready: no browser here (${String(e.message).split('\n')[0]}): the browser build stays as exported`); return 0; }
    const card = await (await browser.newPage()).evaluate(() => { const g = document.createElement('canvas').getContext('webgl2'); const e = g?.getExtension('WEBGL_debug_renderer_info'); return e ? g.getParameter(e.UNMASKED_RENDERER_WEBGL) : ''; });
    if (!card || /swiftshader|llvmpipe|software/i.test(card)) { console.log(`web_ready: no graphics card here (${card || 'none'}): the browser build stays as exported`); return 0; }
    for (const floor of flag('floors', '1,2,3,4,5').split(',')) {
      const page = await browser.newPage({ viewport: { width: 1280, height: 720 } });
      await page.addInitScript(recorder);
      await page.goto(`http://127.0.0.1:${port}/index.html?auto=1&quota=0&seed=${flag('seed', 'ready')}&floor=${floor}`);
      await page.waitForFunction(() => window.gdReady === true, null, { timeout: 180000 });
      const json = (c) => page.evaluate((c) => { window.gdCmd(c); try { return JSON.parse(window.gdResult); } catch { return {}; } }, c);
      await page.evaluate(() => window.gdCmd('alone'));
      let s = {};
      for (const end = Date.now() + 90000; Date.now() < end && !(s.phase && s.depth === Number(floor) && !['arriving', 'riding'].includes(s.phase)); ) { await page.waitForTimeout(250); s = await json('where'); }
      await page.waitForTimeout(6000);
      const made = await page.evaluate(() => window.gdMade.filter((p) => !p.early).map(({ early, ...p }) => p));
      const was = pack(found).programs.length;
      found.push(made);
      console.log(`web_ready: floor ${floor} (${s.place ?? '?'} ${s.depth ?? '?'}, ${s.phase ?? 'no phase'}): ${made.length} programs, ${pack(found).programs.length - was} new`);
      if (!s.phase || s.depth !== Number(floor) || made.length === 0) { console.error('web_ready: that floor never started'); return 1; }
      await page.close();
    }
  } finally {
    await browser?.close();
    srv.kill();
  }
  const js = pageFile(pack(found));
  writeFileSync(join(dir, 'ready.js'), js);
  writeFileSync(index, withTag(readFileSync(index, 'utf8')));
  console.log(`web_ready: ${pack(found).programs.length} programs listed, ready.js ${(js.length / 1024).toFixed(0)} KB`);
  return 0;
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) process.exit(await main());
