// A release is the Windows game and the Linux server, and nothing of the browser game. Promote (scripts/promote-godot.mjs)
// runs here on made-up builds in a temporary folder, never on play/; the release chain (godot/tools/hotfix.mjs) only
// prints its steps or runs stand-ins for them.
//   node --test scripts/promote-godot.test.mjs
import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { existsSync, mkdirSync, mkdtempSync, readdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { test } from 'node:test';
import { fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));

/** A stand-in for an exported game or server: some bytes, then a Godot 4.7 pack holding `files`, as the exporter leaves it. */
function build(files) {
  const u32 = (n) => { const b = Buffer.alloc(4); b.writeUInt32LE(n); return b; };
  const u64 = (n) => { const b = Buffer.alloc(8); b.writeBigUInt64LE(BigInt(n)); return b; };
  const HEAD = 40;
  const bodies = [], table = [u32(Object.keys(files).length)];
  let at = 0;
  for (const [name, text] of Object.entries(files)) {
    const body = Buffer.from(text), label = Buffer.from(name.padEnd(Math.ceil(name.length / 4) * 4, '\0'));
    table.push(u32(label.length), label, u64(at), u64(body.length), Buffer.alloc(16), u32(0));
    bodies.push(body);
    at += body.length;
  }
  const head = Buffer.concat([Buffer.from('GDPC'), u32(4), u32(4), u32(7), u32(2), u32(2), u64(HEAD), u64(HEAD + at)]);
  const pack = Buffer.concat([head, ...bodies, ...table]);
  return Buffer.concat([Buffer.from('MZ the engine itself'), pack, u64(pack.length), Buffer.from('GDPC')]);
}
const game = (id) => build({ 'project.binary': 'settings', 'build_id.txt': `${id}\n` });

/** Runs promote on `builds` ({'windows/GoingDown.exe': bytes, ...}) over a play folder that already holds a release. */
function promote(t, builds) {
  const dir = mkdtempSync(path.join(os.tmpdir(), 'going-down-promote-'));
  t.after(() => rmSync(dir, { recursive: true, force: true }));
  const put = (rel, body) => { mkdirSync(path.dirname(path.join(dir, rel)), { recursive: true }); writeFileSync(path.join(dir, rel), body); };
  put('play/GoingDown.exe', 'the last release');
  put('play/build.json', '{"commit":"last"}');
  put('play/web/index.html', 'the last browser game');
  for (const [rel, body] of Object.entries(builds)) put(`export/${rel}`, body);
  const r = spawnSync(process.execPath, [path.join(here, 'promote-godot.mjs'), 'a test'], {
    encoding: 'utf8', env: { ...process.env, GD_EXPORT_DIR: path.join(dir, 'export'), GD_PLAY_DIR: path.join(dir, 'play') },
  });
  const read = (rel) => readFileSync(path.join(dir, 'play', rel));
  return { code: r.status, out: r.stdout + r.stderr, read, files: readdirSync(path.join(dir, 'play')).sort(), has: (rel) => existsSync(path.join(dir, 'play', rel)) };
}
function unchanged(r) {
  assert.equal(r.code, 1, r.out);
  assert.match(r.out, /Nothing was promoted/);
  assert.equal(String(r.read('GoingDown.exe')), 'the last release');
  assert.equal(String(r.read('build.json')), '{"commit":"last"}');
  assert.deepEqual(r.files, ['GoingDown.exe', 'build.json', 'web']);
}

test('with no browser build the Windows game is promoted, with its build id', (t) => {
  const exe = game('abc1234567');
  const r = promote(t, { 'windows/GoingDown.exe': exe, 'server/GoingDownServer.x86_64': game('abc1234567') });
  assert.equal(r.code, 0, r.out);
  assert.ok(exe.equals(r.read('GoingDown.exe')));
  const info = JSON.parse(r.read('build.json'));
  assert.equal(info.build, 'abc1234567');
  assert.equal(info.note, 'a test');
  assert.match(String(r.read('BUILD.txt')), /New in this build: a test/);
});

test('an old browser build is not published, and the copy already there is left alone', (t) => {
  const r = promote(t, { 'windows/GoingDown.exe': game('abc1234567'), 'server/GoingDownServer.x86_64': game('abc1234567'), 'web/index.html': 'an old export' });
  assert.equal(r.code, 0, r.out);
  assert.equal(String(r.read('web/index.html')), 'the last browser game');
  assert.deepEqual(r.files, ['BUILD.txt', 'GoingDown.exe', 'build.json', 'web']);
});

test('no Windows game: nothing is promoted, whatever else is there', (t) => {
  const r = promote(t, { 'server/GoingDownServer.x86_64': game('abc1234567'), 'web/index.html': 'a browser game' });
  unchanged(r);
  assert.match(r.out, /no Windows game to promote/);
});

test('no Linux server: nothing is promoted', (t) => {
  const r = promote(t, { 'windows/GoingDown.exe': game('abc1234567') });
  unchanged(r);
  assert.match(r.out, /no Linux server to promote/);
});

test('a game and a server of different builds: nothing is promoted', (t) => {
  const r = promote(t, { 'windows/GoingDown.exe': game('abc1234567'), 'server/GoingDownServer.x86_64': game('0ld7654321') });
  unchanged(r);
  assert.match(r.out, /build abc1234567 but the Linux server is build 0ld7654321/);
});

test('a build that does not say which it is: nothing is promoted', (t) => {
  const server = game('abc1234567');
  unchanged(promote(t, { 'windows/GoingDown.exe': build({ 'project.binary': 'settings' }), 'server/GoingDownServer.x86_64': server }));
  unchanged(promote(t, { 'windows/GoingDown.exe': 'half a file', 'server/GoingDownServer.x86_64': server }));
});

function hotfix(...args) {
  const r = spawnSync(process.execPath, [path.join(here, '..', 'godot', 'tools', 'hotfix.mjs'), ...args], { encoding: 'utf8' });
  return { code: r.status, out: r.stdout + r.stderr };
}
const STEPS = ['clean', 'tests', 'export', 'exported', 'play_desktop', 'play_desktop_quota', 'play_down', 'net_local', 'play_late', 'promote', 'package'];

test('the release chain: the Windows game and the server, checked before they are promoted, with no window', () => {
  const r = hotfix('--dry-run', 'a test');
  assert.equal(r.code, 0, r.out);
  const lines = r.out.split(/\r?\n/).filter((l) => /^\[\d+\/\d+\]/.test(l));
  assert.deepEqual(lines.map((l) => /\] (\w+):/.exec(l)[1]), STEPS);
  assert.doesNotMatch(lines.join('\n'), /web/i);
  for (const l of lines.filter((l) => /play_desktop\.mjs|play_down\.mjs/.test(l))) assert.match(l, /--headless=1/);
  assert.match(lines[5], /--quota=20/);
});

test('a step that fails stops the chain before anything is promoted', () => {
  for (const step of ['export', 'exported', 'play_desktop', 'play_desktop_quota']) {
    const r = hotfix('--stub=all', `--fail-at=${step}`, 'a test');
    assert.equal(r.code, 1, r.out);
    assert.match(r.out, new RegExp(`STOPPED at ${step} `));
    assert.doesNotMatch(r.out, /\] promote:/);
  }
});
