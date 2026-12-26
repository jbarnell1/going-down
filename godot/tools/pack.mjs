// Reads what is inside an exported game or server without starting it: Godot appends its pack (PCK) to the end of the
// executable. Used by the check of the exported builds (exported_server_check.mjs) and by promote (scripts/promote-godot.mjs).
import { closeSync, fstatSync, openSync, readSync } from 'node:fs';

const MAGIC = 0x43504447; // "GDPC" little-endian
/** The plain copy of the build id that `npm run godot:export` puts in every build (tools/godot.mjs writeBuildId). */
export const BUILD_ID_FILE = 'build_id.txt';

/** Calls fn(at, size), where at(pos, n) reads n bytes at pos; a read past the end is an error. */
function withFile(file, fn) {
  const fd = openSync(file, 'r');
  try {
    const size = fstatSync(fd).size;
    const at = (pos, n) => {
      const b = Buffer.alloc(n);
      if (pos < 0 || readSync(fd, b, 0, n, pos) !== n) throw new Error('the file ends too early');
      return b;
    };
    return fn(at, size);
  } finally {
    closeSync(fd);
  }
}

/**
 * The file table of a Godot pack (PCK) embedded at the end of an executable (or a .pck file): the paths
 * inside, without res://. Format (core/io/file_access_pack.cpp): an embedded pack ends with its size (u64)
 * and the magic "GDPC"; the pack starts with "GDPC", the format version (2 or 3), the engine's major, minor
 * and patch, flags, the file base (u64); versions 3 and 4 (Godot 4.7.2 writes 4) then have the directory's
 * offset (u64, from the pack's start), version 2 sixteen reserved u32 and the directory right after. The directory: a file count (u32),
 * then per file the path's length (u32), the path (padded), offset (u64, from the file base), size (u64), md5 (16 bytes)
 * and flags (u32). An encrypted directory cannot be read (flag 1); with flag 2 the file base counts from the pack's start.
 */
function readTable(at, size) {
  let start = 0;
  if (at(0, 4).readUInt32LE(0) !== MAGIC) {
    if (at(size - 4, 4).readUInt32LE(0) !== MAGIC) throw new Error('no pack found (no GDPC at its end)');
    const packSize = Number(at(size - 12, 8).readBigUInt64LE(0));
    start = size - 12 - packSize;
    if (start < 0 || at(start, 4).readUInt32LE(0) !== MAGIC) throw new Error('the pack trailer does not point at a pack');
  }
  const h = at(start, 4 + 4 * 5 + 8 + 8);
  const version = h.readUInt32LE(4);
  const engine = `${h.readUInt32LE(8)}.${h.readUInt32LE(12)}.${h.readUInt32LE(16)}`;
  const flags = h.readUInt32LE(20);
  if (flags & 1) throw new Error('the pack directory is encrypted');
  const base = Number(h.readBigUInt64LE(24)) + (flags & 2 ? start : 0);
  let dir;
  if (version === 3 || version === 4) dir = start + Number(h.readBigUInt64LE(32));
  else if (version === 2) dir = start + 4 + 4 * 5 + 8 + 16 * 4;
  else throw new Error(`pack format ${version} is not one this reader knows (2, 3 or 4)`);
  const count = at(dir, 4).readUInt32LE(0);
  if (count > 200000) throw new Error(`implausible file count ${count}`);
  let pos = dir + 4;
  const entries = new Map();
  for (let i = 0; i < count; i++) {
    const len = at(pos, 4).readUInt32LE(0);
    if (len > 4096) throw new Error(`implausible path length ${len} at entry ${i}`);
    const path = at(pos + 4, len).toString('utf8').replace(/\0+$/, '').replace(/^res:\/\//, '');
    const where = at(pos + 4 + len, 16);
    entries.set(path, { at: base + Number(where.readBigUInt64LE(0)), size: Number(where.readBigUInt64LE(8)) });
    pos += 4 + len + 8 + 8 + 16 + 4;
  }
  return { version, engine, entries };
}

/** {version, engine, files}: the pack's format, the engine that wrote it and the paths inside. */
export function packFiles(file) {
  return withFile(file, (at, size) => {
    const { version, engine, entries } = readTable(at, size);
    return { version, engine, files: [...entries.keys()] };
  });
}

/** The build id inside an exported game or server. Throws, in plain words, when there is none to read. */
export function packBuildId(file) {
  return withFile(file, (at, size) => {
    const e = readTable(at, size).entries.get(BUILD_ID_FILE);
    if (!e) throw new Error(`it holds no ${BUILD_ID_FILE}: it was exported before 26 Dec 2026, or not by npm run godot:export`);
    if (e.size > 200) throw new Error(`its ${BUILD_ID_FILE} is ${e.size} bytes, which is no build id`);
    const id = at(e.at, e.size).toString('utf8').trim();
    if (!/^[A-Za-z0-9._+-]{1,64}$/.test(id)) throw new Error(`its ${BUILD_ID_FILE} does not hold a build id`);
    return id;
  });
}
