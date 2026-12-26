import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { copyFileSync, mkdtempSync, mkdirSync, readFileSync, writeFileSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import path from 'node:path';
import { describe, snapshot, fromStatus } from './windows.mjs';

const at = 1800000000000;
const later = at / 1000 + 7200;
const card = snapshot([75, later, 15, later], at);
assert.match(describe(card, at), /25% left.*85% left.*finish current task/);
assert.match(describe(snapshot([0, later, 90, later], at), at), /100% left.*handoff/);
assert.match(describe(snapshot([90, at / 1000, 0, later], at), at), /5h unknown.*check limits/);
assert.equal(describe(card, at + 3600000), 'needs update');
assert.equal(fromStatus({}).week, null);
assert.throws(() => snapshot([101, later]));
assert.throws(() => snapshot(['', later]));
const root = mkdtempSync(path.join(tmpdir(), 'gd-windows-'));
try {
  const hub = path.join(root, 'hub');
  mkdirSync(hub);
  for (const name of ['windows.mjs', 'talk.mjs']) copyFileSync(new URL(name, import.meta.url), path.join(hub, name));
  const run = (name, args, input) => execFileSync(process.execPath, [path.join(hub, name + '.mjs'), ...args], {
    env: { ...process.env, TALK_ROOT: root }, encoding: 'utf8', input
  });
  run('windows', ['claude','--stdin'], JSON.stringify({ extra: 'unrelated', rate_limits: {five_hour:{used_percentage: 45}} }));
  run('windows', ['codex','0','?','99','?']);
  const report = readFileSync(path.join(root,'.local','media','VR2','claude.txt'), 'utf8');
  assert(!report.includes('unrelated'));
  assert.match(run('windows',['show']), /codex .*handoff\s+claude .*55% left.*week unknown/);
  writeFileSync(path.join(root,'.local','answers.json'), JSON.stringify({q1:{ at:new Date().toISOString(),text:'unrelated' }}));
  for (const agent of ['claude','codex']) {
    const args = ['read','--as',agent,'--hook'];
    const first = run('talk',args);
    assert.match(first, /Homelab answers.*q1/);
    assert(!first.includes('unrelated'));
    assert.match(first, /55% left/);
    assert.equal(run('talk',args), '');
  }
} finally {
  rmSync(root, {recursive:true,force:true});
}
console.log('Usage checkpoints and both inboxes passed');
