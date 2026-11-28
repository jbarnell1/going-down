// PT4-HOST: the host moves the crew during a run, through the real dedicated server. Starts the headless server
// (server/server.tscn) on 127.0.0.1 with the game's own room settings (the practice stop, the late floors, the quota),
// then one headless process with two players on their own WebSockets (tools/host_move_client.gd): a guest's move is
// refused; the host moves the crew to floors 3, 6 (the Hanging Ward), 7 (the Reactor) and 1, and both screens follow.
//   node godot/tools/net_host_move.mjs [port]   (port 7420-7439, default 7420)
// Uses a test passphrase (local only). Stops every process it starts. Prints a line ending "N passed, M failed".
import { spawn } from 'node:child_process';
import { existsSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const here = dirname(fileURLToPath(import.meta.url));
const root = resolve(here, '..', '..');
const project = join(root, 'godot');
const godot = process.env.GODOT || join(root, 'tools', 'godot', 'Godot_v4.7.2-stable_win64_console.exe');
if (!existsSync(godot)) throw new Error(`Godot not found at ${godot}`);
const port = Number(process.argv[2] || 7420);
if (!(port >= 7420 && port <= 7439)) throw new Error('port must be 7420-7439');
const BUILD = 'host-move-build';
const SECRET = 'test-passphrase';
const procs = new Set();

function run(args, opts = {}) {
  const p = spawn(godot, ['--headless', '--path', project, ...args], { cwd: root, env: { ...process.env, ...(opts.env || {}) }, stdio: ['ignore', 'pipe', 'pipe'] });
  procs.add(p);
  let out = '';
  p.stdout.on('data', (d) => {
    out += d;
    if (opts.echo) process.stdout.write(String(d).split('\n').filter((l) => l.trim()).map((l) => `  [${opts.echo}] ${l}\n`).join(''));
  });
  p.stderr.on('data', (d) => (out += d));
  const done = new Promise((res) => p.on('exit', (code) => { procs.delete(p); res({ code, out }); }));
  const timer = setTimeout(() => p.kill(), (opts.timeout || 240) * 1000);
  done.then(() => clearTimeout(timer));
  return { p, done, get out() { return out; } };
}

const stopAll = () => { for (const p of procs) p.kill(); };
process.on('exit', stopAll);

const server = run(['res://server/server.tscn', '--', 'server', `port=${port}`, 'bind=127.0.0.1', 'seed=host-move-1', `build=${BUILD}`], { env: { GD_JOIN_SECRET: SECRET }, timeout: 400 });
const t0 = Date.now();
while (!/listening|ready|port/i.test(server.out) && Date.now() - t0 < 60000) await new Promise((r) => setTimeout(r, 250));
await new Promise((r) => setTimeout(r, 1500));

const client = await run(['--script', 'res://tools/host_move_client.gd', '--', `url=ws://127.0.0.1:${port}`, `secret=${SECRET}`, `build=${BUILD}`], { echo: 'players', timeout: 300 }).done;
const line = client.out.split(/\r?\n/).find((l) => l.startsWith('RESULT '));
const checks = line ? JSON.parse(line.slice(7)).checks : [[false, 'the players printed no RESULT']];
const log = server.out;
server.p.kill();
await server.done;
const moved = (log.match(/the host moves the crew/g) || []).length;
checks.push([moved === 4, `the server's log has the host's four moves (${moved})`]);
checks.push([!log.includes(SECRET), 'the passphrase is in no line the server printed']);
checks.push([!/SCRIPT ERROR/.test(log), `the server printed no script error${/SCRIPT ERROR/.test(log) ? ': ' + log.split(/\r?\n/).find((l) => l.includes('SCRIPT ERROR')) : ''}`]);
const passed = checks.filter((c) => c[0]).length;
for (const [ok, text] of checks) console.log(`${ok ? 'ok  ' : 'FAIL'} ${text}`);
console.log(`net_host_move: ${passed} passed, ${checks.length - passed} failed`);
stopAll();
process.exit(passed === checks.length ? 0 : 1);
