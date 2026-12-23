// The browser build's start-up helper (web_ready_page.js, web_ready.mjs), against a stand-in for the browser's WebGL.
//   node godot/tools/web_ready.test.mjs      (no engine, no browser)
import { runInNewContext } from 'node:vm';
import { pack, pageFile, withTag } from './web_ready.mjs';

let passed = 0, failed = 0;
const check = (name, ok, detail = '') => { if (ok) passed++; else failed++; console.log(`${ok ? 'PASS' : 'FAIL'} ${name}${detail ? ` (${detail})` : ''}`); };

const A = { v: '#version 300 es\nin vec3 p;\nvoid main() {\n}', f: '#version 300 es\nout vec4 c;\nvoid main() {\n}', bound: [[0, 'p']], feedback: null };
const B = { ...A, f: `${A.f}\n// b` };
const C = { ...A, bound: [], feedback: [['x', 'y'], 35980] };
const packed = pack([[A, B, A], [A, C]]);

/** A page with the helper in it, and an engine's context; `parallel`: the browser can make programs side by side. */
function page(parallel, list = packed) {
  const log = { compiled: 0, linked: 0 };
  class WebGL2RenderingContext {
    getExtension(n) { return parallel && n === 'KHR_parallel_shader_compile' ? {} : null; }
    createShader(type) { return { type }; }
    shaderSource(s, t) { s.text = t; }
    compileShader(s) { s.compiled = true; log.compiled++; }
    getShaderParameter(s, q) { return q === 35663 ? s.type : Boolean(s.compiled); }
    createProgram() { return { shaders: [], bound: [] }; }
    attachShader(g, s) { g.shaders.push(s); }
    bindAttribLocation(g, i, n) { g.bound.push([i, n]); }
    transformFeedbackVaryings(g, v, m) { g.feedback = [v, m]; }
    linkProgram(g) { g.linked = g.shaders.length === 2 && g.shaders.every((s) => s.compiled); log.linked++; }
    getProgramParameter(g, q) { return q === 37297 ? true : Boolean(g.linked); }
    useProgram(g) { this.using = g; }
    getUniformLocation(g, n) { return { of: g, n }; }
  }
  class HTMLCanvasElement { constructor(on) { this.isConnected = on; } getContext() { return new WebGL2RenderingContext(); } }
  const window = { WebGL2RenderingContext };
  runInNewContext(pageFile(list), { window, WebGL2RenderingContext, HTMLCanvasElement, performance, setTimeout: () => {}, console, JSON, Map, WeakMap, WeakSet, Object });
  new HTMLCanvasElement(false).getContext();   // the engine's own test of the browser
  const gl = new HTMLCanvasElement(true).getContext();
  return { gl, log, window };
}
/** Makes a program as the engine does: fragment first, each shader checked, then linked and checked. */
function engine(gl, p) {
  const shader = (type, t) => { const s = gl.createShader(type); gl.shaderSource(s, t); gl.compileShader(s); return [s, gl.getShaderParameter(s, 35713)]; };
  const [v, okV] = shader(35633, p.v), [f, okF] = shader(35632, p.f);
  const g = gl.createProgram();
  gl.attachShader(g, f);
  gl.attachShader(g, v);
  for (const [i, n] of p.bound) gl.bindAttribLocation(g, i, n);
  if (p.feedback) gl.transformFeedbackVaryings(g, p.feedback[0], p.feedback[1]);
  gl.linkProgram(g);
  gl.useProgram(g);
  return { ok: okV && okF && gl.getProgramParameter(g, 35714), g, used: gl.using };
}

check('the list: one of each, and two of the one a floor makes twice', packed.programs.length === 4, `${packed.programs.length}`);
check('each line of the sources is kept once', packed.lines.length === new Set(packed.lines).size && packed.lines.length === 6, `${packed.lines.length}`);

const p = page(true);
const early = engine(p.gl, B);
check('before the title is drawn nothing is made ahead, and the engine makes its own', early.ok && early.used === early.g && p.log.linked === 1);
p.window.gdReady = true;
check('the moment it is, every program on the list is made', p.log.linked === 1 + packed.programs.length, `${p.log.linked - 1}`);
const before = { ...p.log };
const one = engine(p.gl, A), two = engine(p.gl, A), three = engine(p.gl, C);
check('the engine is given the ones ready made, and nothing is made again', one.ok && two.ok && three.ok && p.log.linked === before.linked && p.log.compiled === before.compiled);
check('each is given out once', one.used !== two.used && one.used !== one.g && two.used !== two.g);
check('its settings are looked up on the program really in use', p.gl.getUniformLocation(one.g, 'u').of === one.used);
const right = (r, q) => r.used.shaders.find((s) => s.type === 35633).text === q.v && r.used.shaders.find((s) => s.type === 35632).text === q.f && JSON.stringify(r.used.bound) === JSON.stringify(q.bound);
check('it is the same program: sources, inputs and outputs', right(one, A) && right(three, C) && JSON.stringify(three.used.feedback) === JSON.stringify(C.feedback));
const third = engine(p.gl, A), other = engine(p.gl, { ...A, f: `${A.f}\n// another card` });
check('one too many, or one not on the list, is made as before', third.ok && other.ok && third.used === third.g && other.used === other.g && p.log.linked === before.linked + 2);
check('and the page counts both', p.window.gdPrograms.used === 3 && p.window.gdPrograms.missed === 2, JSON.stringify(p.window.gdPrograms));

const old = page(false);
old.window.gdReady = true;
const plain = engine(old.gl, A);
check('a browser that cannot make them side by side works as before', plain.ok && plain.used === plain.g && old.log.linked === 1);

const html = '<head></head>\n\t\t<script src="index.js"></script>';
check('the page loads it before the engine, once', withTag(withTag(html)) === '<head></head>\n\t\t<script src="ready.js"></script>\n\t\t<script src="index.js"></script>');
console.log(`${passed} passed, ${failed} failed`);
process.exit(failed ? 1 : 0);
