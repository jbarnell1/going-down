// Run with node hub/test-progress.mjs. Exercise the actual phone page without a live tracker.
import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import { chromium } from 'playwright';

const browser = await chromium.launch();
try {
  const page = await browser.newPage({ viewport: { width: 375, height: 812 } });
  const html = await readFile(new URL('./status.html', import.meta.url), 'utf8');
  const errors = [];
  page.on('pageerror', e => errors.push(e.message));
  const now = Date.now();
  const media = [
    { src: 'R/test.mp3', kind: 'audio', caption: 'Listen', at: new Date(now - 90000).toISOString() },
    { src: 'R/report.txt', kind: 'text', caption: 'Read', at: new Date(now - 60000).toISOString() },
  ];
  const data = {
    state: { title: 'Expired plan', tasks: [{ id: 'R', title: 'Review', status: 'todo', media }], gates: [], decisions: [],
      feed: [{ text: 'Fresh news', at: media[1].at }], startedAt: media[0].at, deadlineAt: media[1].at },
    latest: Array.from({ length: 25 }, (_, i) => ({ kind: 'image', mtime: now - 3600000 - i,
      url: '/files/' + i + '.png', label: 'Older picture' })),
  };
  let offline = false;
  await page.route('**/*', route => {
    const path = new URL(route.request().url()).pathname;
    if (path === '/status') return route.fulfill({ contentType: 'text/html', body: html });
    if (path === '/api/status') return offline ? route.fulfill({ status: 503 }) : route.fulfill({ json: data });
    if (path === '/media/R/report.txt') return route.fulfill({ body: 'Test report' });
    return route.fulfill({ status: 404 });
  });
  await page.goto('http://localhost/status');
  await page.waitForSelector('#latest button', { timeout: 4000 });
  const titles = () => page.locator('#latest b').allTextContents();
  assert.deepEqual((await titles()).slice(0, 3), ['Read', 'Listen', 'Older picture']);
  assert.equal((await titles()).length, 24);
  assert.match(await page.locator('#feed li').first().innerText(), /Fresh news/);
  assert.doesNotMatch(await page.innerText('#meta'), /time budget/);
  assert.equal(await page.innerText('#title'), 'Going Down');
  assert.ok(await page.evaluate(() => document.querySelector('#feed').getBoundingClientRect().top <
    document.querySelector('#steps').getBoundingClientRect().top));
  await page.locator('#latest button').first().click();
  await page.waitForSelector('#boxbody pre:text("Test report")');
  await page.click('#boxclose');
  await page.locator('#latest button').nth(1).click();
  assert.equal(await page.locator('#boxbody audio').getAttribute('src'), '/media/R/test.mp3');
  await page.click('#boxclose');
  await page.selectOption('#mediaFilter', 'audio');
  assert.deepEqual(await titles(), ['Listen']);
  media.push({ src: 'R/old.mp4', kind: 'file', caption: 'Older clip', at: media[0].at },
    { src: 'R/new.mp4', kind: 'video', caption: 'Recent clip', at: media[1].at });
  await page.evaluate(() => tick());
  assert.equal(await page.locator('#mediaFilter option[value="video"]').count(), 1);
  await page.selectOption('#mediaFilter', 'video');
  assert.deepEqual(await titles(), ['Recent clip', 'Older clip']);
  await page.locator('#latest button').last().click();
  assert.equal(await page.locator('#boxbody video[playsinline][controls]').getAttribute('src'), '/media/R/old.mp4');
  await page.keyboard.press('Escape');
  assert.equal(await page.locator('#boxbody video').count(), 0);
  await page.selectOption('#mediaFilter', 'audio');
  offline = true;
  await page.evaluate(() => tick());
  assert.ok((await page.innerText('#sync')).includes('retry'));
  offline = false;
  media.push({ src: 'R/new.webp', kind: 'image', at: new Date(now).toISOString(), caption: 'New shot' });
  await page.evaluate(() => tick());
  assert.deepEqual(await titles(), ['Listen']);
  await page.selectOption('#mediaFilter', '');
  assert.equal((await titles())[0], 'New shot');
  assert.equal((await page.innerText('#sync')).includes('retry'), false);
  assert.deepEqual(errors, []);
  console.log('Progress phone view passed: task uploads, ordering, activity, report, audio, old and new videos, retry and new image.');
} finally {
  await browser.close();
}
