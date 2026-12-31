// Starts the hub on a spare port and checks that its pages answer and that it refuses to serve
// anything outside the folders it is meant to. Run by `npm run check`.
import { spawn } from 'node:child_process';
import http from 'node:http';
import { mkdir, writeFile, unlink } from 'node:fs/promises';
import { randomUUID } from 'node:crypto';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const HERE = path.dirname(fileURLToPath(import.meta.url));
const PORT = 8068;
const child = spawn(process.execPath, [path.join(HERE, 'server.mjs')], { env: { ...process.env, HUB_PORT: String(PORT) }, stdio: 'ignore' });

// Raw request: fetch() would tidy "../" out of the path before sending it.
const get = (p, method = 'GET', body) => new Promise((resolve, reject) => {
  const req = http.request({ host: '127.0.0.1', port: PORT, path: p, method, headers: body ? { 'Content-Type': 'application/json' } : {} }, (res) => {
    let data = '';
    res.on('data', (c) => { data += c; });
    res.on('end', () => resolve({ status: res.statusCode, type: res.headers['content-type'] ?? '', location: res.headers.location, body: data }));
  });
  req.on('error', reject);
  if (body) req.write(body);
  req.end();
});

const failures = [];
const expect = (name, ok, detail = '') => { if (!ok) failures.push(`${name} ${detail}`); };

try {
  for (let i = 0; i < 40; i++) {
    try { await get('/'); break; } catch { await new Promise((r) => setTimeout(r, 100)); }
  }
  for (const p of ['/', '/status', '/questions', '/audition', '/hub.css']) {
    const r = await get(p);
    expect(`GET ${p}`, r.status === 200, `-> ${r.status}`);
  }
  const status = await get('/api/status');
  const parsed = JSON.parse(status.body);
  const play = await get('/play/?bots=3');
  if (parsed.godotBuild) {
    expect('Play goes to the Windows download', play.status === 302 && play.location === '/godot/?bots=3');
    const download = await get('/godot/');
    expect('the Windows download page answers', download.status === 200 && /href="\/godot\/GoingDown[^"]*\.(zip|exe)"/.test(download.body));
  } else {
    expect('Play works before the first promotion', play.status === 200);
  }
  expect('status api has tasks', Array.isArray(parsed.state?.tasks) && parsed.state.tasks.length > 0);
  expect('status api lists latest files', Array.isArray(parsed.latest));
  // Only attached movies are served. A phone may request just two bytes before playback.
  const dir = path.join(HERE, '..', '.local', 'media');
  const name = randomUUID() + '.mp4';
  await mkdir(dir, { recursive: true });
  await writeFile(path.join(dir, name), '0123456789', { flag: 'wx' });
  try {
    const movie = (range) => fetch(`http://127.0.0.1:${PORT}/media/${name}`, range ? { headers: { Range: range } } : {});
    const full = await movie();
    expect('attached video', full.status === 200 && full.headers.get('content-type') === 'video/mp4' && await full.text() === '0123456789');
    for (const [range, bytes, span] of [['0-1','01','0-1'], ['7-','789','7-9'], ['-2','89','8-9'], ['9-20','9','9-9']]) {
      const part = await movie('bytes=' + range);
      expect('seek ' + range, part.status === 206 && part.headers.get('content-range') === 'bytes ' + span + '/10' &&
        part.headers.get('content-length') === String(bytes.length) && await part.text() === bytes);
    }
    const bad = await movie('bytes=10-');
    expect('past end', bad.status === 416 && bad.headers.get('content-range') === 'bytes */10');
  } finally { await unlink(path.join(dir, name)); }
  const qs = JSON.parse((await get('/api/questions')).body);
  expect('questions api has questions', Array.isArray(qs.questions) && qs.questions.length > 0);
  for (const q of qs.questions) {
    if (!q.samples) continue;
    expect('audio options have names and local audio paths', Array.isArray(q.samples) && q.samples.length > 0 &&
      q.samples.every(s => typeof s.label === 'string' && s.label.trim() &&
        /^[a-z0-9_-]+\/[a-z0-9_-]+\.(wav|mp3)$/i.test(s.src)), q.id);
  }

  // Nothing outside the allowed folders, however the path is dressed up.
  for (const p of ['/files/../.local/MACHINE.md', '/files/public/assets/../../.local/answers.json', '/media/../MACHINE.md',
    '/media/..%2fMACHINE.md', '/play/../.local/MACHINE.md', '/play/..%2f.local%2fMACHINE.md', '/files/hub/server.mjs',
    '/files/public/assets/entities/orderly.exe', '/.git/config', '/package.json']) {
    const r = await get(p);
    expect(`blocked ${p}`, r.status === 404, `-> ${r.status}`);
  }
  // Answers: unknown questions and bad bodies are refused; nothing is written by this test.
  expect('unknown question refused', (await get('/api/answers', 'POST', JSON.stringify({ id: 'no-such-question' }))).status === 404);
  expect('bad json refused', (await get('/api/answers', 'POST', '{not json')).status === 400);
  expect('client log refuses bad json', (await get('/api/clientlog', 'POST', '{not json')).status === 400);
  expect('client log refuses a non-object', (await get('/api/clientlog', 'POST', '[1,2]')).status === 400);
  expect('other methods refused', (await get('/status', 'DELETE')).status === 405);
} catch (e) {
  failures.push(`hub smoke crashed: ${e.message}`);
} finally {
  child.kill();
}

if (failures.length) {
  console.error('hub smoke test FAILED:\n  ' + failures.join('\n  '));
  process.exit(1);
}
console.log('hub smoke test: all pages answer, all escapes blocked');
