// The sharded test run (tools/test_shards.mjs) with a stand-in engine, so it takes seconds:
//   node godot/tools/test_shards.test.mjs
// The stand-in (made here, in the temp folder) prints a PASS line per test of each file it is given and its
// totals, like tests/run_tests.gd, and can be told to fail a test, die, or hang. Checked: the batches, the
// engine count and how it goes by free memory, first-files-first, a block of ports for every engine that runs at
// one time, the totals line, the recorded seconds read from logs, and that an engine that fails, dies or hangs
// makes the whole run fail and is never dropped.
import assert from 'node:assert/strict';
import { mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { ENGINE_MEMORY, KEEP_FREE, PORT_BLOCK, batches, choosesItself, releasePorts, roomForOne, shardCount, takePorts, testCommand } from './test_shards.mjs';
import { secondsIn, together } from './test_timings.mjs';

let passed = 0;
const it = async (what, fn) => {
  await fn();
  passed += 1;
  console.log(`PASS  ${what}`);
};

const dir = mkdtempSync(join(tmpdir(), 'gd-shards-test-'));
const project = join(dir, 'godot');
mkdirSync(join(project, 'tests'), { recursive: true });
const FILES = ['test_scripts_load', 'test_export_data', 'a', 'b', 'c', 'd', 'e', 'f', 'g'];
writeFileSync(join(project, 'tests', 'run_tests.gd'), `const FILES: Array[String] = [\n\t${FILES.map((f) => `"${f}"`).join(', ')},\n]\n`);
writeFileSync(join(project, 'tests', 'timings.json'), JSON.stringify({ quick: { a: 30, b: 20, c: 10, d: 10, e: 5, f: 5, g: 1 } }));
const fake = join(dir, 'fake_engine.mjs');
writeFileSync(fake, `
const args = process.argv.slice(2);
const after = args.slice(args.indexOf('--') + 1);
const named = after.filter((a) => !a.startsWith('--'));
const files = named.length > 0 ? named : ${JSON.stringify(FILES)};
const base = after.find((a) => a.startsWith('--port-base='));
console.log('fake engine ' + base);
const t0 = Date.now();
if (process.env.FAKE_WAIT) await new Promise((r) => setTimeout(r, Number(process.env.FAKE_WAIT)));
let p = 0, f = 0;
for (const file of files) {
  for (const t of ['one', 'two']) {
    if (process.env.FAKE_DIE === file && t === 'two') process.exit(3);
    if (process.env.FAKE_HANG === file) setInterval(() => {}, 1000);
    if (process.env.FAKE_HANG === file) await new Promise(() => {});
    if (process.env.FAKE_FAIL === file + '.' + t) { f++; console.log('FAIL  ' + file + '.' + t + '  (0.0 s)'); console.log('        - made to fail'); }
    else { p++; console.log('PASS  ' + file + '.' + t + '  (0.1 s)'); }
  }
}
console.log('fake span ' + base + ' ' + t0 + ' ' + Date.now());
console.log(p + ' passed, ' + f + ' failed in 0.1 s');
process.exit(f === 0 ? 0 : 1);
`);

/** Runs the command with the stand-in; returns [exit code, printed lines]. */
async function run(rest, env = {}, free = undefined) {
  const set = { GD_TEST_PORT_RANGE: '4920-4999', GD_TEST_SHARDS: '', ...env };
  const saved = Object.fromEntries(Object.keys(set).map((k) => [k, process.env[k]]));
  Object.assign(process.env, set);
  const lines = [];
  const log = console.log;
  console.log = (...a) => lines.push(a.join(' '));
  let code;
  try {
    code = await testCommand({ root: dir, project, engine: process.execPath, prefix: [fake], rest, ...(free ? { free } : {}) });
  } finally {
    console.log = log;
    for (const [k, v] of Object.entries(saved)) {
      if (v === undefined) delete process.env[k];
      else process.env[k] = v;
    }
    releasePorts();
  }
  return [code, lines];
}

await it('the batches: every file once, the dearest first, the last ones small, none over the longest but a file that is', () => {
  const secs = Object.fromEntries(Array.from({ length: 200 }, (_x, i) => [`f${i}`, i === 7 ? 500 : 1 + ((i * 37) % 90)]));
  const files = Object.keys(secs);
  for (const n of [1, 3, 6]) {
    const g = batches(files, secs, n);
    assert.deepEqual(g.flatMap((x) => x.files).sort(), [...files].sort());
    assert.deepEqual(g[0].files, ['f7'], 'the dearest file starts first, alone');
    for (const x of g) {
      assert.ok(x.secs <= 300 || x.files.length === 1, `${x.secs} s in a batch of ${x.files.length}`);
      assert.deepEqual(x.files, files.filter((f) => x.files.includes(f)), 'in the order they are listed');
    }
    assert.ok(g.at(-1).secs <= 60, `the last batch is small (${g.at(-1).secs} s)`);
  }
  const cheap = Array.from({ length: 100 }, (_x, i) => `c${i}`);
  assert.ok(batches([...cheap, 'new'], Object.fromEntries(cheap.map((c) => [c, 2])), 3)[0].files.includes('new'), 'a file with no time yet is started early: it may be a dear one');
  assert.deepEqual(batches([], {}, 3), []);
});

await it('the engines end together even when the recorded seconds are wrong', () => {
  // Every third file really takes three times what is recorded: each batch goes to the engine that is free first.
  const secs = Object.fromEntries(Array.from({ length: 200 }, (_x, i) => [`f${i}`, 1 + ((i * 37) % 90)]));
  const real = (f) => secs[f] * (Number(f.slice(1)) % 3 === 0 ? 3 : 1);
  const ends = [0, 0, 0];
  for (const g of batches(Object.keys(secs), secs, 3)) ends[ends.indexOf(Math.min(...ends))] += g.files.reduce((a, f) => a + real(f), 0);
  assert.ok(Math.max(...ends) - Math.min(...ends) < 0.05 * Math.max(...ends), `ends ${ends.join(', ')}`);
});

await it('free memory: the first engine always; one more only while enough stays free, the young ones counted as grown', () => {
  assert.ok(roomForOne(0, []), 'never none at all');
  assert.ok(roomForOne(KEEP_FREE + ENGINE_MEMORY, [600]));
  assert.ok(!roomForOne(KEEP_FREE + ENGINE_MEMORY - 1, [600]));
  assert.ok(!roomForOne(KEEP_FREE + ENGINE_MEMORY * 1.5, [0]), 'one just started has not taken its share yet');
  assert.ok(roomForOne(KEEP_FREE + ENGINE_MEMORY * 2, [0]));
});

await it('seconds from logs: summed by file, brought to one pace, the middle one taken', () => {
  const log = (k) => `[s1] PASS  a.one  (${10 * k}.0 s)\n[s1] FAIL  a.two  (${2 * k}.0 s)\nPASS  b.one  (${4 * k}.0 s)\n[s1] 3 passed, 0 failed in 9 s\n`;
  assert.deepEqual(secondsIn(log(1)), { 'a.one': 10, 'a.two': 2, 'b.one': 4 });
  assert.deepEqual(together([secondsIn(log(1)), secondsIn(log(3))]), { a: 12, b: 4 }, 'a run three times slower says the same');
  assert.deepEqual(together([{ 'a.x': 10 }, { 'a.x': 10, 'c.x': 5 }, { 'a.x': 10, 'c.x': 7 }]), { a: 10, c: 6 });
  // The newest log says which tests a file has: one gone does not count, a new one does.
  assert.deepEqual(together([{ 'a.x': 10, 'a.gone': 9, 'b.x': 1 }, { 'a.x': 10, 'a.new': 5 }]), { a: 15, b: 1 });
});

await it('the runner\'s block of ports is the size tests/test_ports.gd hands out', () => {
  const gd = readFileSync(join(dirname(fileURLToPath(import.meta.url)), '..', 'tests', 'test_ports.gd'), 'utf8');
  assert.equal(Number(/const SIZE := (\d+)/.exec(gd)?.[1]), PORT_BLOCK);
});

await it('the shard count: --shards=N, auto, GD_TEST_SHARDS, and one by default', () => {
  assert.equal(shardCount(undefined, ''), 1);
  assert.equal(shardCount(undefined, '3'), 3);
  assert.equal(shardCount('auto', '1'), 1, 'GD_TEST_SHARDS=1 overrides auto');
  assert.ok(shardCount('auto', '') >= 1 && shardCount('auto', '') <= 6);
  assert.equal(shardCount('4', '2'), 4, 'a number given wins');
  assert.throws(() => shardCount('0', ''));
  assert.ok(choosesItself('auto', '') && choosesItself('auto', 'auto') && choosesItself(undefined, 'auto'), 'nobody named a number');
  assert.ok(!choosesItself('auto', '3') && !choosesItself('4', '') && !choosesItself(undefined, ''), 'a number named is kept to, whatever is free');
});

await it('three engines: every test once, first files first, a block of ports each, the totals line', async () => {
  const [code, lines] = await run(['--quick', '--shards=3']);
  assert.equal(code, 0, lines.join('\n'));
  assert.equal(lines.at(-1).replace(/in [\d.]+ s/, 'in T s'), '18 passed, 0 failed in T s');
  const results = lines.filter((l) => /^\[[^\]]+\] (PASS|FAIL)  /.test(l));
  assert.equal(new Set(results.map((l) => l.split('  ')[1])).size, 18);
  const firstAt = Math.max(...lines.map((l, i) => (l.startsWith('[first] ') ? i : -1)));
  const shardAt = lines.findIndex((l) => /^\[s\d\] PASS/.test(l));
  assert.ok(firstAt < shardAt, 'the first files finish before any shard starts');
  const bases = lines.filter((l) => /^\[s\d\] fake engine/.test(l)).map((l) => Number(l.split('=')[1]));
  assert.equal(bases.length, 3);
  assert.equal(overlaps(lines).clash, 0, 'each engine that runs at one time its own ports');
  for (const b of bases) assert.ok(b >= 4920 && b + PORT_BLOCK - 1 <= 4999);
});

/** From the stand-ins' own clocks: the most that ran at once, and pairs that ran at once on the same ports. */
function overlaps(lines) {
  const spans = lines.map((l) => /fake span --port-base=(\d+) (\d+) (\d+)/.exec(l)).filter(Boolean).map((m) => m.slice(1).map(Number));
  let most = 0;
  let clash = 0;
  for (const [i, a] of spans.entries()) {
    most = Math.max(most, spans.filter((b) => b[1] <= a[1] && a[1] < b[2]).length);
    clash += spans.filter((b, j) => j > i && a[0] === b[0] && a[1] < b[2] && b[1] < a[2]).length;
  }
  return { most, clash, bases: new Set(spans.map((x) => x[0])).size };
}

await it('more batches than engines: never more at once than asked for, on ports of their own, every test once', async () => {
  const secs = JSON.stringify({ quick: { a: 300, b: 290, c: 280, d: 270, e: 260, f: 250, g: 240 } });
  const kept = readFileSync(join(project, 'tests', 'timings.json'), 'utf8');
  writeFileSync(join(project, 'tests', 'timings.json'), secs);
  try {
    const [code, lines] = await run(['--quick', '--shards=2'], { FAKE_WAIT: '300' });
    assert.equal(code, 0, lines.join('\n'));
    assert.match(lines.at(-1), /^18 passed, 0 failed in/);
    assert.deepEqual(overlaps(lines), { most: 2, clash: 0, bases: 2 });
    // auto: with little free, one engine after another, all through the same batches; with plenty, more at once.
    const [c1, l1] = await run(['--quick', '--shards=auto'], { FAKE_WAIT: '100', GD_TEST_PORT_RANGE: '5000-5199' }, () => KEEP_FREE);
    assert.equal(c1, 0, l1.join('\n'));
    assert.match(l1.at(-1), /^18 passed, 0 failed in/);
    assert.equal(overlaps(l1).most, 1, 'little free memory: one at a time');
    const [c2, l2] = await run(['--quick', '--shards=auto'], { FAKE_WAIT: '300', GD_TEST_PORT_RANGE: '5000-5199' }, () => KEEP_FREE + 20 * ENGINE_MEMORY);
    assert.equal(c2, 0, l2.join('\n'));
    assert.equal(overlaps(l2).clash, 0);
    assert.ok(overlaps(l2).most >= Math.min(2, shardCount('auto', '')), 'plenty free: several');
    const [c3, l3] = await run(['--quick', '--shards=auto'], { FAKE_WAIT: '300', GD_TEST_SHARDS: '3' }, () => 0);
    assert.equal(c3, 0);
    assert.equal(overlaps(l3).most, 3, 'GD_TEST_SHARDS=3 is three, whatever is free');
  } finally {
    writeFileSync(join(project, 'tests', 'timings.json'), kept);
  }
});

await it('one failing test in one engine: the run fails, with the right totals', async () => {
  const [code, lines] = await run(['--quick', '--shards=3'], { FAKE_FAIL: 'c.two' });
  assert.equal(code, 1);
  assert.equal(lines.at(-1).replace(/in [\d.]+ s/, 'in T s'), '17 passed, 1 failed in T s');
});

await it('an engine that dies part way: the run fails and says which engine', async () => {
  const [code, lines] = await run(['--quick', '--shards=3'], { FAKE_DIE: 'b' });
  assert.equal(code, 1);
  assert.ok(lines.some((l) => /^FAIL  engine s\d \(.*\bb\b.*\): ended \(exit 3\) without printing its totals/.test(l)), lines.join('\n'));
  assert.match(lines.at(-1), /^\d+ passed, 1 failed in/);
});

await it('an engine that hangs: killed at the timeout, and the run fails', async () => {
  const [code, lines] = await run(['--quick', '--shards=2'], { FAKE_HANG: 'g', GODOT_TIMEOUT: '3' });
  assert.equal(lines.filter((l) => /^\[[^\]]+\] PASS  /.test(l)).length, 16, 'the other eight files were still run');
  assert.equal(code, 1);
  assert.ok(lines.some((l) => /^FAIL  engine s\d .*timed out after 3 s/.test(l)), lines.join('\n'));
});

await it('one engine (no --shards): the engine\'s own lines and exit code; a dead engine is a failure', async () => {
  const [code, lines] = await run(['--quick']);
  assert.equal(code, 0);
  assert.ok(!lines.some((l) => l.startsWith('[')), 'no prefixes');
  assert.match(lines.at(-1), /^18 passed, 0 failed in/);
  const [dead, dl] = await run(['--quick'], { FAKE_DIE: 'a' });
  assert.notEqual(dead, 0);
  assert.ok(dl.some((l) => l.startsWith('FAIL  engine (the only one)')));
});

await it('ports: two runs at once never get the same block; a held --port-base is refused', async () => {
  // Two runs of two blocks each: four blocks must fit the 80-port test range whatever PORT_BLOCK grows to (20 at most).
  process.env.GD_TEST_PORT_RANGE = '4920-4999';
  const a = await takePorts(2, undefined, [4920, 4999]);
  const b = await takePorts(2, undefined, [4920, 4999]);
  assert.ok(Math.abs(a - b) >= 2 * PORT_BLOCK, `${a} and ${b} overlap`);
  await assert.rejects(takePorts(1, a, [4920, 4999]), /reserved by another test run/);
  releasePorts();
  assert.equal(await takePorts(1, a, [4920, 4999]), a, 'free again once released');
  releasePorts();
});

rmSync(dir, { recursive: true, force: true });
console.log(`${passed} passed, 0 failed`);
