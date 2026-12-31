// The hub: one small always-on server for checking in on the game.
//   /            links and the current build
//   /godot/      the promoted Windows game to download
//   /play/       goes to /godot/; before the first promotion, the first browser version from .live/
//   /status      the loop's progress file and the newest screenshots and renders
//   /questions   open questions for the owner to answer; answers are saved to .local/answers.json
// No dependencies. Binds to localhost only; put it behind a private reverse proxy to reach it remotely.
import http from 'node:http';
import { promises as fs, createReadStream } from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const HERE = path.dirname(fileURLToPath(import.meta.url));
const ROOT = path.resolve(HERE, '..');
const PORT = Number(process.env.HUB_PORT || 8066);
const LIVE = path.join(ROOT, '.live');
const ANSWERS = path.join(ROOT, '.local', 'answers.json');
const QUESTIONS = path.join(ROOT, 'loop', 'questions.json');
const PROGRESS = path.join(ROOT, 'loop', 'PROGRESS.md');
const STATE = path.join(ROOT, 'loop', 'state.json');
const MEDIA = path.join(ROOT, '.local', 'media');
// Folders the Status page watches for new output, and what each holds.
const GALLERIES = [
  ['Game screenshot', 'test-results/shots'],
  ['Floor map', 'test-results/floors'],
  ['Character render', 'assets_src/renders'],
  ['Game asset', 'public/assets'],
  ['Voice take', 'assets_src/voice'],
];
const KIND = { '.png': 'image', '.jpg': 'image', '.jpeg': 'image', '.webp': 'image', '.txt': 'text', '.glb': 'model', '.mp3': 'audio', '.wav': 'audio' };
const MIME = {
  '.mp4': 'video/mp4',
  '.html': 'text/html; charset=utf-8', '.js': 'text/javascript; charset=utf-8', '.mjs': 'text/javascript; charset=utf-8',
  '.css': 'text/css; charset=utf-8', '.json': 'application/json; charset=utf-8', '.png': 'image/png', '.jpg': 'image/jpeg',
  '.jpeg': 'image/jpeg', '.webp': 'image/webp', '.svg': 'image/svg+xml', '.glb': 'model/gltf-binary', '.gltf': 'model/gltf+json',
  '.bin': 'application/octet-stream', '.mp3': 'audio/mpeg', '.ogg': 'audio/ogg', '.wav': 'audio/wav', '.wasm': 'application/wasm',
  '.woff2': 'font/woff2', '.ico': 'image/x-icon', '.txt': 'text/plain; charset=utf-8', '.map': 'application/json',
};

const esc = (s) => String(s).replace(/[&<>"]/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c]));

function send(res, code, body, type = 'text/html; charset=utf-8', extra = {}) {
  res.writeHead(code, { 'Content-Type': type, 'Cache-Control': 'no-store', 'X-Content-Type-Options': 'nosniff', ...extra });
  res.end(body);
}

// Resolve rel inside base, or return null if it would escape.
function inside(base, rel) {
  const p = path.resolve(base, '.' + path.sep + rel);
  return p === base || p.startsWith(base + path.sep) ? p : null;
}

async function readJson(file, fallback) {
  try { return JSON.parse(await fs.readFile(file, 'utf8')); } catch { return fallback; }
}

async function serveFile(res, file, extra = {}, movieRequest = null) {
  try {
    const st = await fs.stat(file);
    if (!st.isFile()) return false;
    let start = 0, end = st.size - 1;
    const range = movieRequest?.headers.range?.match(/^bytes=(\d*)-(\d*)$/i);
    if (movieRequest) extra = { ...extra, 'Accept-Ranges': 'bytes' };
    if (range) {
      start = range[1] ? Number(range[1]) : Math.max(0, st.size - Number(range[2]));
      if (range[1] && range[2]) end = Math.min(end, Number(range[2]));
      if (start > end) {
        send(res, 416, '', 'text/plain', { 'Content-Range': 'bytes */' + st.size });
        return true;
      }
      extra['Content-Range'] = `bytes ${start}-${end}/${st.size}`;
    }
    res.writeHead(range ? 206 : 200, {
      'Content-Type': MIME[path.extname(file).toLowerCase()] || 'application/octet-stream',
      'Content-Length': end - start + 1, 'Cache-Control': 'no-store', 'X-Content-Type-Options': 'nosniff', ...extra,
    });
    if (movieRequest?.method === 'HEAD') res.end();
    else {
      const stream = createReadStream(file, range ? { start, end } : {});
      res.once('close', () => stream.destroy());
      stream.on('error', () => res.destroy()).pipe(res);
    }
    return true;
  } catch { return false; }
}

// Every watched output file, newest first: this is what makes new work show up without being announced.
async function latestFiles(limit = 40) {
  const out = [];
  async function walk(rel, d, label) {
    let entries;
    try { entries = await fs.readdir(path.join(ROOT, rel), { withFileTypes: true }); } catch { return; }
    for (const e of entries) {
      const r = rel + '/' + e.name;
      if (e.isDirectory() && d > 0) await walk(r, d - 1, label);
      else if (e.isFile() && KIND[path.extname(e.name).toLowerCase()]) {
        const st = await fs.stat(path.join(ROOT, r));
        out.push({ url: '/files/' + r, name: r.split('/').slice(-2).join('/'), label, kind: KIND[path.extname(e.name).toLowerCase()], mtime: st.mtimeMs, size: st.size });
      }
    }
  }
  for (const [label, dir] of GALLERIES) await walk(dir, 3, label);
  return out.sort((a, b) => b.mtime - a.mtime).slice(0, limit);
}

async function promotedBuild() {
  const dir = path.join(ROOT, 'play');
  const build = await readJson(path.join(dir, 'build.json'), null);
  if (typeof build?.commit !== 'string' || !build.commit.trim()) return null;
  const game = await fs.stat(path.join(dir, 'GoingDown.exe')).catch(() => null);
  return game?.isFile() && game.size > 0 ? build : null;
}

// What a visitor downloads: the zip made for this build (scripts/package-godot.mjs names it in build.json), or the game
// itself while there is none. Never an older build's zip.
async function windowsDownload(build) {
  const named = typeof build.zip === 'string' && /^GoingDown-[0-9-]+\.zip$/.test(build.zip) ? build.zip : null;
  for (const name of [named, 'GoingDown.exe']) {
    const st = name && (await fs.stat(path.join(ROOT, 'play', name)).catch(() => null));
    if (st?.isFile() && st.size > 0) return { name, file: path.join(ROOT, 'play', name), size: st.size };
  }
  return null;
}

/** A build's time as a person reads it, in this PC's own time: 'Saturday, December 26 at 6:43 PM'. */
function plainTime(iso) {
  const t = new Date(iso ?? NaN);
  return Number.isNaN(t.getTime()) ? 'at an unknown time' : t.toLocaleString('en-US', { weekday: 'long', month: 'long', day: 'numeric', hour: 'numeric', minute: '2-digit' });
}

async function downloadPage(build) {
  const d = await windowsDownload(build);
  return page('Going Down for Windows', `<h1>Going Down for Windows</h1>
<p>Build <strong>${esc(build.commit)}</strong>, ready ${esc(plainTime(build.promotedAt || build.builtAt))}.<br>${esc(build.note || '')}</p>
<div class="tiles"><a class="tile" href="/godot/${esc(d.name)}"><strong>Download</strong><span>${esc(d.name)}, ${Math.round(d.size / 1048576)} MB</span></a></div>
<p>${d.name.endsWith('.zip') ? 'Unzip it on a Windows PC and run GoingDown.exe.' : 'Run it on a Windows PC.'} The game is no longer played in the browser.</p>`);
}

async function apiStatus() {
  const qs = await readJson(QUESTIONS, { questions: [] });
  const ans = await readJson(ANSWERS, {});
  return {
    serverTime: Date.now(),
    state: await readJson(STATE, null),
    latest: await latestFiles(),
    live: await readJson(path.join(LIVE, 'version.json'), null),
    godotBuild: await promotedBuild(),
    questionsOpen: qs.questions.filter((q) => !ans[q.id]).length,
  };
}

const page = (title, body, refresh = '') => `<!doctype html><html lang="en"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">${refresh}<title>${esc(title)}</title>
<link rel="stylesheet" href="/hub.css"></head><body><main>
<nav><a href="/">Hub</a><a href="/play/">Play</a><a href="/status">Progress</a><a href="/questions">Questions</a></nav>
${body}</main></body></html>`;

async function home() {
  const promoted = await promotedBuild();
  const v = promoted ?? await readJson(path.join(LIVE, 'version.json'), null);
  const qs = await readJson(QUESTIONS, { questions: [] });
  const ans = await readJson(ANSWERS, {});
  const open = qs.questions.filter((q) => !ans[q.id]).length;
  const build = v
    ? `<p>Live build: <strong>${esc(v.commit || 'unknown')}</strong>, deployed ${esc(plainTime(v.promotedAt || v.deployedAt))}.<br>${esc(v.note || '')}</p>`
    : '<p>No build has been deployed yet. The first one appears here after the loop finishes project setup.</p>';
  return page('Going Down hub', `<h1>Going Down</h1>${build}
<div class="tiles">
${promoted
    ? '<a class="tile" href="/godot/"><strong>Play</strong><span>Download the last known-good build for Windows.</span></a>'
    : '<a class="tile" href="/play/"><strong>Play</strong><span>The last known-good build. Add <code>?bots=3</code> to fill the crew with bots.</span></a>'}
<a class="tile" href="/status"><strong>Progress</strong><span>The roadmap, what is being built right now, and every new picture and asset as it lands.</span></a>
<a class="tile" href="/questions"><strong>Questions</strong><span>${open} waiting for you. The loop carries on with defaults until you answer.</span></a>
</div>`);
}


function readBody(req, limit = 20000) {
  return new Promise((resolve, reject) => {
    let size = 0; const chunks = [];
    req.on('data', (c) => { size += c.length; if (size > limit) { reject(new Error('too large')); req.destroy(); } else chunks.push(c); });
    req.on('end', () => resolve(Buffer.concat(chunks).toString('utf8')));
    req.on('error', reject);
  });
}

async function saveAnswer(req, res) {
  let body;
  try { body = JSON.parse(await readBody(req)); } catch { return send(res, 400, '{"error":"bad json"}', MIME['.json']); }
  const qs = await readJson(QUESTIONS, { questions: [] });
  const q = qs.questions.find((x) => x.id === body.id);
  if (!q) return send(res, 404, '{"error":"unknown question"}', MIME['.json']);
  const allowed = new Set((q.options || []).map((o) => o.id));
  const choices = Array.isArray(body.choices) ? body.choices.filter((c) => allowed.has(c)) : [];
  const text = typeof body.text === 'string' ? body.text.slice(0, 4000) : '';
  const answers = await readJson(ANSWERS, {});
  answers[q.id] = { choices: q.type === 'single' ? choices.slice(0, 1) : choices, text, at: new Date().toISOString() };
  await fs.mkdir(path.dirname(ANSWERS), { recursive: true });
  const tmp = ANSWERS + '.tmp';
  await fs.writeFile(tmp, JSON.stringify(answers, null, 2));
  await fs.rename(tmp, ANSWERS);
  send(res, 200, JSON.stringify({ ok: true, answer: answers[q.id] }), MIME['.json']);
}

// What a player's device reports when the game's picture fails (see src/game/diagnostics.ts):
// the graphics chip, its limits and what the game was doing. Kept in .local, never committed.
async function clientLog(req, res) {
  let entry;
  try { entry = JSON.parse(await readBody(req, 8000)); } catch { return send(res, 400, '{"error":"bad json"}', MIME['.json']); }
  if (typeof entry !== 'object' || entry === null || Array.isArray(entry)) return send(res, 400, '{"error":"bad entry"}', MIME['.json']);
  const file = path.join(ROOT, '.local', 'client-log.jsonl');
  await fs.mkdir(path.dirname(file), { recursive: true });
  try { if ((await fs.stat(file)).size > 2_000_000) await fs.rename(file, file + '.old'); } catch { /* no log yet */ }
  await fs.appendFile(file, JSON.stringify({ received: new Date().toISOString(), ...entry }) + '\n');
  send(res, 200, '{"ok":true}', MIME['.json']);
}

const server = http.createServer(async (req, res) => {
  try {
    const url = new URL(req.url, 'http://x');
    let p;
    try { p = decodeURIComponent(url.pathname); } catch { return send(res, 400, 'Bad request', 'text/plain'); }

    if (req.method === 'POST' && p === '/api/answers') return saveAnswer(req, res);
    if (req.method === 'POST' && p === '/api/clientlog') return clientLog(req, res);
    if (req.method !== 'GET' && req.method !== 'HEAD') return send(res, 405, 'Method not allowed', 'text/plain');

    if (p === '/') return send(res, 200, await home());
    if (p === '/status') return (await serveFile(res, path.join(HERE, 'status.html'))) || send(res, 404, '', 'text/plain');
    if (p === '/api/status') return send(res, 200, JSON.stringify(await apiStatus()), MIME['.json']);
    if (p === '/api/progress.md') return (await serveFile(res, PROGRESS)) || send(res, 404, '', 'text/plain');
    if (p.startsWith('/media/')) {
      // Only explicit attachments, never automatically discovered movies in the galleries.
      const ext = path.extname(p).toLowerCase();
      const file = KIND[ext] || ext === '.mp4' ? inside(MEDIA, p.slice('/media/'.length)) : null;
      return (file && (await serveFile(res, file, {}, ext === '.mp4' ? req : null))) || send(res, 404, 'Not found', 'text/plain');
    }
    if (p === '/hub.css') return (await serveFile(res, path.join(HERE, 'hub.css'))) || send(res, 404, '', 'text/plain');
    if (p === '/questions') return (await serveFile(res, path.join(HERE, 'questions.html'))) || send(res, 404, '', 'text/plain');
    // The voice audition page: every take of every announcer line, for choosing by ear.
    if (p === '/audition') return (await serveFile(res, path.join(ROOT, 'assets_src', 'voice', 'audition.html'))) || send(res, 404, 'No audition page yet', 'text/plain');
    if (p === '/api/questions') {
      const qs = await readJson(QUESTIONS, { questions: [] });
      return send(res, 200, JSON.stringify({ questions: qs.questions, answers: await readJson(ANSWERS, {}) }), MIME['.json']);
    }
    if (p.startsWith('/files/')) {
      const rel = p.slice('/files/'.length);
      const ok = GALLERIES.some(([, dir]) => rel.startsWith(dir + '/')) && KIND[path.extname(rel).toLowerCase()];
      const file = ok ? inside(ROOT, rel) : null;
      return (file && (await serveFile(res, file))) || send(res, 404, 'Not found', 'text/plain');
    }
    // The promoted Windows game. An old browser build left on this PC is never served.
    if (p === '/godot') return send(res, 302, '', 'text/plain', { Location: '/godot/' });
    if (p.startsWith('/godot/')) {
      const build = await promotedBuild();
      const rel = p.slice('/godot/'.length);
      if (!build) return send(res, 404, page('No build yet', '<h1>No Windows build yet</h1><p>Check <a href="/status">Progress</a>.</p>'));
      if (rel === '' || rel === 'index.html') return send(res, 200, await downloadPage(build));
      const d = await windowsDownload(build);
      const asked = d && rel === d.name;
      return (asked && (await serveFile(res, d.file, { 'Content-Disposition': `attachment; filename="${d.name}"` }))) || send(res, 404, 'Not found', 'text/plain');
    }
    if (p === '/play' || p === '/play/' || p === '/play/index.html') {
      if (await promotedBuild()) return send(res, 302, '', 'text/plain', { Location: '/godot/' + url.search });
      if (p === '/play') return send(res, 302, '', 'text/plain', { Location: '/play/' + url.search });
    }
    if (p.startsWith('/play/')) {
      let rel = p.slice('/play/'.length) || 'index.html';
      if (rel.endsWith('/')) rel += 'index.html';
      const file = inside(LIVE, rel);
      if (file && (await serveFile(res, file))) return;
      if (rel === 'index.html') return send(res, 200, page('No build yet', '<h1>No build yet</h1><p>The loop has not deployed a playable build. Check <a href="/status">Progress</a>.</p>'));
      return send(res, 404, 'Not found', 'text/plain');
    }
    send(res, 404, 'Not found', 'text/plain');
  } catch (err) {
    send(res, 500, 'Server error', 'text/plain');
    console.error(err);
  }
});

server.listen(PORT, '127.0.0.1', () => console.log(`hub listening on http://127.0.0.1:${server.address().port}`));
