// The build note in play/BUILD.txt says "New in this build:" once, whatever note promote is given.
//   node --test scripts/build-note.test.mjs
import assert from 'node:assert/strict';
import { test } from 'node:test';
import { buildNote, buildNoteLine } from './build-note.mjs';

test('a plain note gets the words once', () => {
  assert.equal(buildNoteLine('the toys stand on the floor.'), 'New in this build: the toys stand on the floor.');
});

test('a note that already begins with the words does not get them twice', () => {
  const line = buildNoteLine('New in this build: the lift terminal sounds no longer play under the voice.');
  assert.equal(line, 'New in this build: the lift terminal sounds no longer play under the voice.');
  assert.equal(line.match(/new in this build/gi).length, 1);
});

test('any case, spacing or repeat of the words is cut', () => {
  assert.equal(buildNote('  new in this build:new in this build :  fixes.'), 'fixes.');
  assert.equal(buildNote('NEW IN THIS BUILD fixes'), 'fixes');
});

test('the words inside a note are kept', () => {
  assert.equal(buildNote('fixes what is New in this build: list'), 'fixes what is New in this build: list');
});

test('no note, no line', () => {
  assert.equal(buildNoteLine(''), '');
  assert.equal(buildNoteLine('New in this build:'), '');
  assert.equal(buildNoteLine(undefined), '');
});
