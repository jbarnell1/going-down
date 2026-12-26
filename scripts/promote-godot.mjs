// Copies a CHECKED Godot build to the one fixed place the owner runs it from: play/ (not in git).
//   play/GoingDown.exe      the Windows game
//   play/BUILD.txt          when it was built and from which commit, in plain words
//   play/build.json         the same for the hub and the packager, with the build id
// The Linux server is not copied: it goes to the home box from godot/export/server/. It must be there and carry the
// same build id as the game, because a server refuses a game with another id. A wrong pair changes nothing in play/.
// The browser game is no longer released (the owner, 26 Dec 2026): one in godot/export/web is not looked at, and an
// old copy in play/web is left as it is.
// GD_EXPORT_DIR and GD_PLAY_DIR name other folders (the tests: scripts/promote-godot.test.mjs).
// Run it only after the playthroughs passed on godot/export/ (npm run godot:export writes there):
//   npm run godot:promote -- "one line about what is new"
import { execSync } from 'node:child_process';
import { cpSync, existsSync, mkdirSync, readdirSync, renameSync, rmSync, statSync, writeFileSync } from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { packBuildId } from '../godot/tools/pack.mjs';
import { buildNote, buildNoteLine } from './build-note.mjs';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const from = path.resolve(root, process.env.GD_EXPORT_DIR || path.join('godot', 'export'));
const play = path.resolve(root, process.env.GD_PLAY_DIR || 'play');
const note = buildNote(process.argv.slice(2).join(' '));
const exe = path.join(from, 'windows', 'GoingDown.exe');
const server = path.join(from, 'server', 'GoingDownServer.x86_64');
const stop = (why) => { console.error(`${why} Nothing was promoted.`); process.exit(1); };
const idOf = (what, file) => {
  if (!existsSync(file)) stop(`There is no ${what} to promote (${file}): run npm run godot:export first.`);
  try { return packBuildId(file); } catch (e) { return stop(`Cannot read the build id of the ${what} (${file}): ${e.message}.`); }
};
const build = idOf('Windows game', exe);
const serverBuild = idOf('Linux server', server);
if (build !== serverBuild) stop(`The Windows game is build ${build} but the Linux server is build ${serverBuild}: run npm run godot:export to make both again.`);
const sh = (cmd) => execSync(cmd, { cwd: root, encoding: 'utf8', stdio: ['ignore', 'pipe', 'ignore'] }).trim();
let commit = 'unknown';
let dirty = false;
try { commit = sh('git rev-parse --short HEAD'); dirty = sh('git status --porcelain -- godot').length > 0; } catch { /* not a git checkout */ }

mkdirSync(play, { recursive: true });
// The game file: copy beside the old one, then swap, so a half-written file is never the one that runs.
const target = path.join(play, 'GoingDown.exe');
const next = target + '.next';
cpSync(exe, next);
try {
  rmSync(target, { force: true });
  renameSync(next, target);
} catch (e) {
  rmSync(next, { force: true });
  console.error(`Could not replace ${target}: close the game if it is running, then run this again. (${e.code ?? e.message})`);
  process.exit(1);
}

// Every floor ships inside the game (IP1): nothing goes beside it. Extra .pck files an older promote put here are
// removed, so the folder and the friends' zip hold only the game.
for (const old of readdirSync(play).filter((f) => f.endsWith('.pck'))) rmSync(path.join(play, old), { force: true });

const builtAt = statSync(exe).mtime;
const info = { builtAt: builtAt.toISOString(), promotedAt: new Date().toISOString(), commit, uncommittedChanges: dirty, build, note };
writeFileSync(path.join(play, 'build.json'), JSON.stringify(info, null, 2) + '\n');
writeFileSync(path.join(play, 'BUILD.txt'), [
  'Going Down, Windows build',
  `Built: ${builtAt.toLocaleString('en-US', { dateStyle: 'full', timeStyle: 'short' })}`,
  `From commit: ${commit}${dirty ? ' plus changes not yet committed' : ''}`,
  buildNoteLine(note),
  '',
  'Run GoingDown.exe. Esc shows the controls.',
  '',
].filter((l, i, a) => l !== '' || a[i - 1] !== '').join('\r\n'));
console.log(`promoted to play/ (${commit}${dirty ? ', with uncommitted changes' : ''}), built ${builtAt.toISOString()}; the game and the server are both build ${build}`);
