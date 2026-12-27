import assert from 'node:assert/strict';
import { spawn } from 'node:child_process';
import { once } from 'node:events';
import * as fs from 'node:fs/promises';
import os from 'node:os';
import path from 'node:path';
import { createInterface } from 'node:readline';
import test from 'node:test';
import { fileURLToPath } from 'node:url';

test('Play leads to the promoted Windows game, and an old browser build is never served', { timeout: 20000 }, async (t) => {
  const root = await fs.mkdtemp(path.join(os.tmpdir(), 'going-down-hub-'));
  await fs.mkdir(path.join(root, 'hub'));
  const entry = path.join(root, 'hub', 'server.mjs');
  await fs.copyFile(fileURLToPath(new URL('./server.mjs', import.meta.url)), entry);
  const child = spawn(process.execPath, [entry], {
    env: { ...process.env, HUB_PORT: '0' }, stdio: ['ignore', 'pipe', 'inherit'], windowsHide: true,
  });
  const exited = once(child, 'exit');
  t.after(async () => {
    child.kill();
    await exited;
    await fs.rm(root, { recursive: true, force: true });
  });
  const lines = createInterface({ input: child.stdout });
  const [startup] = await once(lines, 'line');
  lines.close();
  const base = startup.match(/http:\/\/127\.0\.0\.1:\d+$/)[0];
  const get = (route) => fetch(base + route);
  assert.match(await (await get('/play/')).text(), /No build yet/);

  const legacy = path.join(root, '.live');
  await fs.mkdir(legacy);
  await fs.writeFile(path.join(legacy, 'index.html'), 'prototype entry');
  await fs.writeFile(path.join(legacy, 'version.json'), JSON.stringify({ commit: 'prototype-1' }));
  assert.equal(await (await get('/play/')).text(), 'prototype entry');
  assert.match(await (await get('/')).text(), /prototype-1/);

  // An old browser build, whole, from before the browser game was dropped: it is on disk and never served.
  const web = path.join(root, 'play', 'web');
  await fs.mkdir(web, { recursive: true });
  for (const file of ['index.html', 'index.js', 'index.wasm', 'index.pck']) await fs.writeFile(path.join(web, file), 'old browser game');
  const manifest = path.join(root, 'play', 'build.json');
  const build = { commit: 'promoted-2', promotedAt: '2026-11-19T10:00:00Z', note: 'Checked client' };
  await fs.writeFile(manifest, JSON.stringify(build));
  assert.equal(await (await get('/play/')).text(), 'prototype entry', 'no Windows game yet: nothing is promoted');
  const none = await get('/godot/');
  assert.equal(none.status, 404);
  assert.match(await none.text(), /No Windows build yet/);

  await fs.writeFile(path.join(root, 'play', 'GoingDown.exe'), 'the windows game');
  await fs.writeFile(path.join(root, 'play', 'GoingDown-2026-11-01-0900.zip'), 'an older zip');
  for (const route of ['/play', '/play/', '/play/index.html']) {
    const game = await get(route + '?bots=3&debug=1');
    assert.match(await game.text(), /href="\/godot\/GoingDown\.exe"/, route);
    assert.equal(new URL(game.url).search, '?bots=3&debug=1');
    assert.equal(new URL(game.url).pathname, '/godot/');
  }
  assert.match(await (await get('/')).text(), /promoted-2/);
  for (const route of ['/', '/godot/']) {
    const text = await (await get(route)).text();
    assert.doesNotMatch(text, /2026-11-19T10/, 'a build time is shown in plain words, not as a timestamp');
    assert.match(text, /November 19 at \d+:\d\d.[AP]M/, route);
  }
  assert.equal((await (await get('/api/status')).json()).godotBuild.commit, 'promoted-2');
  for (const file of ['index.js', 'index.wasm', 'index.pck', 'GoingDown-2026-11-01-0900.zip', '../build.json', '..%2fbuild.json']) {
    assert.equal((await get('/godot/' + file)).status, 404, file);
  }
  assert.doesNotMatch(await (await get('/godot/index.html')).text(), /old browser game/);
  const exe = await get('/godot/GoingDown.exe');
  assert.equal(exe.headers.get('content-disposition'), 'attachment; filename="GoingDown.exe"');
  assert.equal(await exe.text(), 'the windows game');

  await fs.writeFile(path.join(root, 'play', 'GoingDown-2026-11-19-0957.zip'), 'this zip');
  await fs.writeFile(manifest, JSON.stringify({ ...build, zip: 'GoingDown-2026-11-19-0957.zip' }));
  assert.match(await (await get('/godot/')).text(), /href="\/godot\/GoingDown-2026-11-19-0957\.zip"/);
  assert.equal(await (await get('/godot/GoingDown-2026-11-19-0957.zip')).text(), 'this zip');
  await fs.writeFile(manifest, JSON.stringify({ ...build, zip: '../build.json' }));
  assert.match(await (await get('/godot/')).text(), /href="\/godot\/GoingDown\.exe"/, 'only a zip of the game is ever offered');

  await fs.writeFile(manifest, '{}');
  assert.equal(await (await get('/play/')).text(), 'prototype entry', 'missing commit cannot identify a release');
  await fs.writeFile(manifest, JSON.stringify(build));
  await fs.rename(path.join(root, 'play', 'GoingDown.exe'), path.join(root, 'play', 'held'));
  assert.equal(await (await get('/play/')).text(), 'prototype entry');
  assert.match(await (await get('/')).text(), /prototype-1/);
  assert.equal(await fs.readFile(path.join(web, 'index.html'), 'utf8'), 'old browser game', 'the old files are left on disk');
});
