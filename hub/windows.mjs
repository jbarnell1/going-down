// Main checkout only. Percent USED, reset in epoch seconds for 5h and week. ? means unknown.
// node hub/windows.mjs codex 14 1798333500 17 1798860548
// node hub/windows.mjs claude --stdin   (Claude Code status line JSON)
// node hub/windows.mjs show
import { readFileSync, mkdirSync, writeFileSync, renameSync } from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const dir = fileURLToPath(new URL('../.local/media/VR2/', import.meta.url));
const agents = ['codex', 'claude'];
const file = agent => path.join(dir, agent + '.txt');

function number(value, max) {
  if (value == null || value === '?') return null;
  if (!/^\d+(\.\d+)?$/.test(String(value)) || Number(value) > max) throw Error('Invalid reading');
  return Number(value);
}

export function snapshot(values, now = Date.now()) {
  function pair(used, reset) {
    const pct = number(used, 100);
    return pct == null ? null : { used: pct, reset: number(reset, 1e10) };
  }
  return { at: now, short: pair(values[0], values[1]), week: pair(values[2], values[3]) };
}

export function fromStatus(input) {
  const a = input?.rate_limits?.five_hour;
  const b = input?.rate_limits?.seven_day;
  return snapshot([a?.used_percentage, a?.resets_at, b?.used_percentage, b?.resets_at]);
}

export function describe(data, now = Date.now()) {
  if (!data?.at || now < data.at || now - data.at >= 3600000) return 'needs update';
  const left = w => !w || (w.reset != null && w.reset * 1000 <= now) ? null : Math.floor(100 - w.used);
  const a = left(data.short), b = left(data.week);
  const mode = (a != null && a <= 10) || (b != null && b <= 10) ? 'handoff'
    : a == null || b == null ? 'check limits' : Math.min(a,b) <= 25 ? 'finish current task' : 'available';
  const show = (value, w) => value == null ? 'unknown' : value + '% left' +
    (w.reset == null ? '' : ' until ' + new Date(w.reset * 1000).toISOString().slice(5,16) + 'Z');
  return '5h ' + show(a, data.short) + ' / week ' + show(b, data.week) + ' / ' + mode;
}

function main([agent, ...args]) {
  if (agent !== 'show') {
    if (!agents.includes(agent)) throw Error();
    const stdin = agent === 'claude' && args[0] === '--stdin';
    if (!stdin && args.length !== 4) throw Error();
    const data = stdin ? fromStatus(JSON.parse(readFileSync(0, 'utf8'))) : snapshot(args);
    if (!data.short && !data.week) return;
    mkdirSync(dir, { recursive: true });
    const tmp = file(agent) + '.' + process.pid + '.tmp';
    writeFileSync(tmp, JSON.stringify(data));
    renameSync(tmp, file(agent));
    if (stdin) return;
  }
  for (const name of agents) {
    let data;
    try { data = JSON.parse(readFileSync(file(name), 'utf8')); } catch {}
    console.log(name, describe(data));
  }
}
if (process.argv[1] && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  try { main(process.argv.slice(2)); }
  catch { console.error('Window report rejected. Check agent, percentages and reset seconds.'); process.exitCode = 1; }
}
