// First copied from the client trial on 16 Nov 2026; this file is now edited here (see godot/README.md).
// The scripted playthrough (tools/playthrough.mjs) on the browser build, through the page's test hook
// (window.gdCmd). Chromium runs under its REAL autoplay rules, and the run starts with a real click on
// the start screen's PLAY ALONE, as a person's would (under ?auto=1 the click never captures the mouse).
// Usage (server already running on <port>): node play_web.mjs <port> [--query=&quality=full] [--only=first]
import { createRequire } from 'node:module';
import { dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { playthrough } from './playthrough.mjs';

const here = dirname(fileURLToPath(import.meta.url));
const require = createRequire(import.meta.url);
const { chromium } = require('playwright');

const port = Number(process.argv[2] ?? 4440);
const query = (process.argv.find((a) => a.startsWith('--query=')) ?? '--query=').slice(8);
const only = (process.argv.find((a) => a.startsWith('--only=')) ?? '--only=').slice(7);

const browser = await chromium.launch({ channel: process.env.GD_BROWSER_CHANNEL || undefined, headless: true, args: ['--use-angle=default', '--enable-gpu', '--ignore-gpu-blocklist'] });
const page = await browser.newPage({ viewport: { width: 1280, height: 720 } });
const consoleLines = [];
page.on('console', (m) => consoleLines.push(`${m.type()}: ${m.text()}`));
page.on('pageerror', (e) => consoleLines.push(`pageerror: ${e.message}`));
const t0 = Date.now();
// quota=0 (with auto=1): no floor quota, so the playthrough's one reading is enough to call the lift. BC1: assignments=0,
// as in play_desktop.mjs without a quota: the Clinic's required job is off.
await page.goto(`http://127.0.0.1:${port}/index.html?auto=1&quota=0&assignments=0${query}`);
await page.waitForFunction(() => window.gdReady === true, null, { timeout: 180000 });
const firstFrameMs = await page.evaluate(() => window.gdFirstFrameMs);
console.log(`first frame ${Math.round(firstFrameMs)} ms (page ${Date.now() - t0} ms)`);
// The start screen comes first; the click lands on its PLAY ALONE button (the middle of the page), so
// the run starts with a real click as before. Then the face step: it opens on the last face (or the
// smile), and a returning player's one key, Enter, keeps it. Wait until the room on this page has
// started the run.
await page.mouse.click(640, 360);
await page.waitForFunction(() => { window.gdCmd('screen'); try { return JSON.parse(window.gdResult).screen === 'face'; } catch { return false; } }, null, { timeout: 10000 });
await page.keyboard.press('Enter');
await page.waitForFunction(() => { window.gdCmd('state'); try { return JSON.parse(window.gdResult).phase !== undefined; } catch { return false; } }, null, { timeout: 60000 });

await playthrough(
  {
    cmd: (c) => page.evaluate((c) => { window.gdCmd(c); return window.gdResult; }, c),
    screenshot: (path) => page.screenshot({ path }),
    wait: (ms) => page.waitForTimeout(ms),
    close: () => browser.close(),
    consoleLines,
  },
  { shots: resolve(here, '../export/shots'), only, firstFrameMs, query, programs: () => page.evaluate(() => window.gdPrograms ?? null) },
);
