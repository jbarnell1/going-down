// First copied from the client trial on 16 Nov 2026; this file is now edited here (see godot/README.md).
// The scripted playthrough (tools/playthrough.mjs) on the Windows build: the release's gate (tools/hotfix.mjs). Starts
// export/windows/GoingDown.exe with `auto=1` (it never captures the mouse) and a test channel on 127.0.0.1, sends
// commands over it, and also asserts sound by measuring the audio buses (Master, Voice, Entity, Scare, Effects,
// Ambience, UI peaks). Closes the game at the end.
// Usage: node play_desktop.mjs [--headless=1] [--quota=20] [--port=4441] [--quality=full] [--only=first]
//   --headless=1  no window (Godot's --headless; the release uses this). Nothing is drawn, so no pictures are saved and
//                 the one check that measures the picture is skipped, by name.
//   --quota=N     the floor quota on, capped at N credits: the refused call, the met quota, BANK refused, the next floor.
//                 Without it there is none, so one reading is enough to call the lift, and the run goes on to day 2.
//                 BC1: with it the Clinic's required job is on and really done (tools/bed_job.mjs); without it the job is
//                 off (assignments=0), so the two runs show the lift with and without one.
// Without --headless=1 it opens a small window and saves pictures through the game's own `shot` command: start
// .local/guard-mouse.ps1 beside it.
import { spawn } from 'node:child_process';
import { connect } from 'node:net';
import { dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { playthrough } from './playthrough.mjs';

const here = dirname(fileURLToPath(import.meta.url));
const arg = (k, d) => (process.argv.find((a) => a.startsWith(`--${k}=`)) ?? `--${k}=${d}`).split('=')[1];
const port = Number(arg('port', 4441));
const quality = arg('quality', 'full');
const only = arg('only', '');
const headless = arg('headless', '0') === '1';
const quota = Number(arg('quota', 0));
const dir = resolve(here, '../export/windows');

const consoleLines = [];
const t0 = Date.now();
const game = spawn(resolve(dir, 'GoingDown.exe'), [...(headless ? ['--headless'] : ['--resolution', '960x540', '--position', '40,40']), '--', 'auto=1', `quota=${quota}`, ...(quota ? [] : ['assignments=0']), `quality=${quality}`, `testport=${port}`], { cwd: dir, stdio: ['ignore', 'pipe', 'pipe'] });
const keep = (b) => { for (const l of b.toString().split(/\r?\n/)) if (l.trim()) consoleLines.push(l); };
game.stdout.on('data', keep);
game.stderr.on('data', keep);
let exited = false;
let closing = false;
game.on('error', (e) => { console.log(`FAIL the game did not start: ${e.message}`); process.exit(1); });
game.on('exit', (code) => {
  exited = true;
  if (closing) return;
  console.log(`FAIL the game stopped by itself (exit ${code})`, consoleLines.slice(-10));
  process.exit(1);
});
process.on('exit', () => { if (!exited) game.kill(); });

// The test channel: one command per line, one reply per line.
let sock = null;
for (let i = 0; i < 200 && !sock && !exited; i++) {
  sock = await new Promise((res) => {
    const s = connect(port, '127.0.0.1', () => res(s));
    s.on('error', () => res(null));
  });
  if (!sock) await new Promise((r) => setTimeout(r, 150));
}
if (!sock) {
  console.log('FAIL could not reach the game\'s test channel', consoleLines.slice(-10));
  process.exit(1);
}
let buf = '';
const waiting = [];
sock.on('error', () => { /* the game's exit is reported above */ });
sock.on('data', (d) => {
  buf += d.toString();
  let i;
  while ((i = buf.indexOf('\n')) >= 0) {
    const line = buf.slice(0, i);
    buf = buf.slice(i + 1);
    waiting.shift()?.(line);
  }
});
const cmd = (c) => new Promise((res) => { waiting.push(res); sock.write(c + '\n'); });
// The start screen comes first: press its PLAY ALONE (the button's own code path), then the face step
// (Enter keeps the face it opens on: the editor's own key path), then ready once the run answers.
for (let i = 0; i < 200; i++) {
  if ((await cmd('ui alone')) === 'ok') break;
  await new Promise((r) => setTimeout(r, 100));
}
let faceStep = '';
for (let i = 0; i < 50 && faceStep !== 'face'; i++) {
  faceStep = JSON.parse(await cmd('screen')).screen;
  if (faceStep !== 'face') await new Promise((r) => setTimeout(r, 100));
}
if (faceStep !== 'face') console.log(`FAIL the face step did not come after PLAY ALONE (screen ${faceStep})`);
await cmd('draw done');
let ready = false;
for (let i = 0; i < 200 && !ready; i++) {
  try { ready = JSON.parse(await cmd('state')).phase !== undefined; } catch { /* not yet */ }
  if (!ready) await new Promise((r) => setTimeout(r, 100));
}
const firstFrameMs = Date.now() - t0;
console.log(`desktop ready ${firstFrameMs} ms after launch (quality ${quality}, ${headless ? 'no window' : 'in a window'}, ${quota ? `the floor quota on, capped at ${quota}` : 'no floor quota'})`);
await cmd('click');

await playthrough(
  {
    cmd,
    screenshot: (path) => cmd(`shot ${path}`),
    wait: (ms) => new Promise((r) => setTimeout(r, ms)),
    close: async () => {
      closing = true;
      sock.write('quit\n');
      await new Promise((r) => setTimeout(r, 800));
      if (!exited) game.kill();
      sock.destroy();
    },
    consoleLines,
  },
  { shots: resolve(here, '../export/shots/desktop'), only, report: `playthrough-desktop${quota ? '-quota' : ''}.json`, firstFrameMs, busPeaks: true, noPictures: headless, quota, job: quota > 0 },
);
