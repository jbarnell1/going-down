// Brings godot/tests/timings.json (which shares the test files out, tools/test_shards.mjs) up to date from the
// logs of test runs already made, so nobody has to run anything for it:
//   node godot/tools/test_timings.mjs LOG [LOG ...]              the quick set's seconds (key "quick")
//   node godot/tools/test_timings.mjs --key=default LOG [...]    another set's
// Give the newest log last. Per test: the middle one of the logs' seconds, each log first brought to the first
// one's pace (a run beside other programs is slower all over); a file is the sum of the tests the newest log with
// it has, so new checks count at once. Files no longer in run_tests.gd are dropped; a file in no log keeps what it
// had. Prints what moved most.
import { readFileSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { testFiles } from './test_shards.mjs';

/** Seconds by test (file.test) in one log, engine prefixes or none. */
export function secondsIn(text) {
  const per = {};
  for (const l of text.split(/\r?\n/)) {
    const m = /^(?:\[[^\]]+\] )?(?:PASS|FAIL)  ([^.\s]+\.\S+)  \((\d+(?:\.\d+)?) s\)/.exec(l);
    if (m) per[m[1]] = Number(m[2]);
  }
  return per;
}

/** Seconds by test file from the logs' seconds by test, the newest last. */
export function together(logs) {
  const paced = logs.map((x) => {
    const both = Object.keys(x).filter((k) => k in logs[0]);
    const sum = (o) => both.reduce((a, k) => a + o[k], 0);
    const pace = sum(x) > 0 ? sum(logs[0]) / sum(x) : 1;
    return Object.fromEntries(Object.entries(x).map(([k, v]) => [k, v * pace]));
  });
  const out = {};
  const fileOf = (test) => test.split('.')[0];
  const done = new Set();
  for (const x of [...paced].reverse()) {
    const tests = Object.keys(x).filter((k) => !done.has(fileOf(k)));
    for (const k of tests) {
      const v = paced.filter((y) => k in y).map((y) => y[k]).sort((a, b) => a - b);
      out[fileOf(k)] = (out[fileOf(k)] ?? 0) + (v[(v.length - 1) >> 1] + v[v.length >> 1]) / 2;
      done.add(fileOf(k));
    }
  }
  return Object.fromEntries(Object.entries(out).map(([k, v]) => [k, Math.round(v * 10) / 10]));
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  const args = process.argv.slice(2);
  const key = args.find((a) => a.startsWith('--key='))?.slice(6) ?? 'quick';
  const names = args.filter((a) => !a.startsWith('--'));
  if (names.length === 0) {
    console.error('usage: node godot/tools/test_timings.mjs [--key=quick|default|full] LOG [LOG ...]');
    process.exit(2);
  }
  const project = join(dirname(fileURLToPath(import.meta.url)), '..');
  const file = join(project, 'tests', 'timings.json');
  const all = JSON.parse(readFileSync(file, 'utf8'));
  const was = all[key] ?? {};
  const known = new Set(testFiles(project));
  const got = together(names.map((n) => secondsIn(readFileSync(n, 'utf8'))));
  const now = Object.fromEntries(Object.entries({ ...was, ...got }).filter(([k]) => known.has(k)).sort(([a], [b]) => (a < b ? -1 : 1)));
  all[key] = now;
  writeFileSync(file, `${JSON.stringify(all, null, 2)}\n`);
  const sum = (o) => Object.values(o).reduce((a, b) => a + b, 0).toFixed(0);
  console.log(`${key}: ${Object.keys(now).length} files, ${sum(now)} s in all (was ${Object.keys(was).length} files, ${sum(was)} s); with no time yet: ${[...known].filter((k) => !(k in now)).join(', ') || 'none'}`);
  const moved = Object.keys(now).map((k) => [k, now[k] - (was[k] ?? 0)]).sort((a, b) => Math.abs(b[1]) - Math.abs(a[1]));
  for (const [k, d] of moved.slice(0, 10)) console.log(`  ${k}: ${was[k] ?? 'none'} -> ${now[k]} (${d > 0 ? '+' : ''}${d.toFixed(1)})`);
}
