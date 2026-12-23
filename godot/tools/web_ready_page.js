// The browser build's own start-up helper (written into the exported page by tools/web_ready.mjs; no engine code here).
//
// The engine makes its graphics programs one at a time and waits for each (about 85 ms apiece in a browser on Windows),
// so starting a game froze the page for 15 seconds. A browser can make them side by side while the title screen is up:
// this file asks for every program the build is known to need as soon as the first frame is drawn, and when the engine
// asks for one of them later it is given the one already made. A program that is not on the list, a browser without
// KHR_parallel_shader_compile, or a list from another graphics card all work as they did without this file.
(() => {
  const PACK = /*PACK*/null;
  const P = window.WebGL2RenderingContext && WebGL2RenderingContext.prototype;
  if (!PACK || !P) return;
  const VS = 35633, FS = 35632, TYPE = 35663, COMPILED = 35713, FINISHED = 37297;
  const real = {};
  for (const k of Object.getOwnPropertyNames(P)) {
    const d = Object.getOwnPropertyDescriptor(P, k);
    if (typeof d.value === 'function') real[k] = d.value;
  }
  const status = window.gdPrograms = { listed: PACK.programs.length, used: 0, missed: 0, left: PACK.programs.length, ms: -1 };
  const text = PACK.shaders.map((runs) => {
    const out = [];
    for (let i = 0; i < runs.length; i += 2) for (let j = 0; j < runs[i + 1]; j++) out.push(PACK.lines[runs[i] + j]);
    return out.join('\n');
  });
  const key = (v, f, bound, feedback) => JSON.stringify([v, f, bound, feedback]);
  const made = new Map(), given = new WeakMap(), parts = new WeakMap(), source = new WeakMap();
  const waiting = new WeakSet();
  let ctx = null, ready = false;

  const make = (gl) => {
    if (!real.getExtension.call(gl, 'KHR_parallel_shader_compile')) return;
    const shaders = new Map();
    const shader = (type, i) => {
      const k = `${type} ${i}`;
      if (!shaders.has(k)) {
        const s = real.createShader.call(gl, type);
        real.shaderSource.call(gl, s, text[i]);
        real.compileShader.call(gl, s);
        shaders.set(k, s);
      }
      return shaders.get(k);
    };
    for (const [v, f, bound, feedback] of PACK.programs) {
      const g = real.createProgram.call(gl);
      real.attachShader.call(gl, g, shader(FS, f));
      real.attachShader.call(gl, g, shader(VS, v));
      for (const [i, name] of bound) real.bindAttribLocation.call(gl, g, i, name);
      if (feedback) real.transformFeedbackVaryings.call(gl, g, feedback[0], feedback[1]);
      real.linkProgram.call(gl, g);
      const k = key(text[v], text[f], bound, feedback);
      made.set(k, [...(made.get(k) ?? []), g]);
    }
    const all = [...made.values()].flat(), t0 = performance.now();
    const poll = () => {
      // In order, and no further than the first unfinished one: each question costs the title a little.
      while (all.length && real.getProgramParameter.call(gl, all[0], FINISHED)) all.shift();
      status.left = all.length;
      if (all.length) setTimeout(poll, 250);
      else status.ms = Math.round(performance.now() - t0);
    };
    poll();
  };

  // The engine also opens a throwaway context to test the browser; the game's own canvas is the one on the page.
  const open = HTMLCanvasElement.prototype.getContext;
  HTMLCanvasElement.prototype.getContext = function (...a) {
    const gl = open.apply(this, a);
    if (!ctx && this.isConnected && gl instanceof WebGL2RenderingContext) {
      ctx = gl;
    }
    return gl;
  };

  // The game sets window.gdReady when the title is drawn (client/main.gd), so the title comes no later. In that same
  // moment, not a timer's: someone who presses PLAY at once has the floor being built before any timer runs.
  Object.defineProperty(window, 'gdReady', {
    configurable: true,
    get: () => ready,
    set: (on) => {
      const first = on && !ready;
      ready = on;
      if (first && ctx) try { make(ctx); } catch (e) { console.warn(`ready.js: ${e.message}`); }
    },
  });

  const part = (g) => { if (!parts.has(g)) parts.set(g, { v: null, f: null, bound: [], feedback: null }); return parts.get(g); };
  const compile = (gl, s) => { if (s && waiting.delete(s)) real.compileShader.call(gl, s); };
  P.shaderSource = function (s, t) { source.set(s, t); real.shaderSource.call(this, s, t); };
  P.compileShader = function (s) { waiting.add(s); };   // put off until its program is known not to be ready made
  P.getShaderParameter = function (s, q) { return q === COMPILED && waiting.has(s) ? true : real.getShaderParameter.call(this, s, q); };
  P.attachShader = function (g, s) { part(g)[real.getShaderParameter.call(this, s, TYPE) === VS ? 'v' : 'f'] = s; real.attachShader.call(this, g, s); };
  P.bindAttribLocation = function (g, i, name) { part(g).bound.push([i, name]); real.bindAttribLocation.call(this, g, i, name); };
  P.transformFeedbackVaryings = function (g, names, mode) { part(g).feedback = [[...names], mode]; real.transformFeedbackVaryings.call(this, g, names, mode); };
  P.linkProgram = function (g) {
    const p = part(g);
    const k = this === ctx ? key(source.get(p.v), source.get(p.f), p.bound, p.feedback) : '';
    const spare = made.get(k)?.pop();   // a program holds its own settings, so each is given out once
    if (spare) {
      given.set(g, spare);
      status.used++;
      return;
    }
    if (ready) status.missed++;
    compile(this, p.v);
    compile(this, p.f);
    real.linkProgram.call(this, g);
  };
  for (const n of ['useProgram', 'getProgramParameter', 'getProgramInfoLog', 'getUniformLocation', 'getActiveUniform', 'getActiveUniforms',
    'getUniformBlockIndex', 'uniformBlockBinding', 'getActiveUniformBlockParameter', 'getActiveUniformBlockName', 'getUniformIndices',
    'getAttribLocation', 'getActiveAttrib', 'getUniform', 'getFragDataLocation', 'getTransformFeedbackVarying', 'validateProgram', 'deleteProgram', 'isProgram']) {
    P[n] = function (g, ...rest) { return real[n].call(this, g ? given.get(g) ?? g : g, ...rest); };
  }
})();
