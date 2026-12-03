// FIX41: heldSeconds (tools/late_hold.mjs), which the late playthrough's PY1 check adds to the game's 30 s.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { heldSeconds } from './late_hold.mjs';

test('no hold: nothing held', () => {
  assert.equal(heldSeconds([], 200, 230), 0);
});
test('one hold let go: its length', () => {
  assert.equal(heldSeconds([{ t: 210, held: true }, { t: 222.5, held: false }], 200, 242.5), 12.5);
});
test('a hold still on at the bell counts up to the bell', () => {
  assert.equal(heldSeconds([{ t: 230, held: true }], 200, 245), 15);
});
test('holds before the car came or after the bell do not count, and two holds add up', () => {
  const ev = [{ t: 150, held: true }, { t: 160, held: false }, { t: 205, held: true }, { t: 208, held: false }, { t: 220, held: true }, { t: 224, held: false }, { t: 260, held: true }];
  assert.equal(heldSeconds(ev, 200, 250), 7);
});
test('events out of order are read in host time', () => {
  assert.equal(heldSeconds([{ t: 222, held: false }, { t: 212, held: true }], 200, 240), 10);
});
