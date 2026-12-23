"use strict";

// One seed function for every particle on the face and on the mannequin: the
// same index gives the same particle, on every load, in both bundles. A
// Wang-style integer mix (0x45d9f3b) rather than gradient noise, because the
// stipple wants hard-edged, pixel-aligned dots; coherent noise would smooth
// exactly what PARTICLE_IDENTITY requires to stay sharp.
function hash01(i) {
  let n = Math.imul(i + 1, 0x45d9f3b);
  n = Math.imul(n ^ (n >>> 16), 0x45d9f3b);
  return ((n ^ (n >>> 16)) >>> 0) / 4294967296;
}

// A second destination for the same particles, inspired by the supplied mask.
// Two broad lobes, hollow eyes, a central ridge and an open oval mouth.
function maskTargets() {
  const targets = [];
  const golden = Math.PI * (3 - Math.sqrt(5));
  // The mask geometry keeps its historical call sites, so the approved
  // silhouette stays bit-identical: same indices, same function, same dots.
  const random = hash01;
  function add(x, y, z, shade) { targets.push({ x, y, z, shade }); }
  function loop(count, cx, cy, rx, ry, angle, tube, depth, fill) {
    const c = Math.cos(angle), s = Math.sin(angle);
    for (let i = 0; i < count; i++) {
      const a = 2 * Math.PI * random(i * 5), b = 2 * Math.PI * random(i * 5 + 1);
      const interior = fill && i % 4 === 0;
      const r = interior ? Math.sqrt(random(i * 5 + 2)) * .88 : 1 + tube * Math.cos(b);
      const x = rx * r * Math.cos(a), y = ry * r * Math.sin(a);
      add(cx + x * c - y * s, cy + x * s + y * c,
        depth + (interior ? .12 * Math.sqrt(1 - r * r) : .13 * Math.sin(b)),
        interior ? 1.05 : 1.75);
    }
  }
  loop(730, -.34, -.45, .32, .39, .32, .10, .03, true);
  loop(820, .31, -.51, .34, .42, .32, .10, .08, true);
  loop(410, -.20, .00, .084, .126, .28, .25, .22, false);
  loop(450, .10, -.025, .105, .125, .42, .24, .23, false);
  loop(470, -.14, .64, .13, .18, .34, .18, .20, false);
  for (let i = 0; i < 380; i++) {
    const u = (i + .5) / 380, a = i * golden;
    const center = .015 - .18 * u + .025 * Math.sin(Math.PI * u);
    add(center + .026 * Math.cos(a), -.68 + 1.33 * u,
      .26 + .055 * Math.sin(a), 1.7);
  }
  // Curved cheeks join the eye rims to the mouth, leaving its opening clear.
  for (let i = 0; i < 400; i++) {
    const u = (i + .5) / 400, a = i * golden, side = i % 2 ? 1 : -1;
    const span = .24 * (1 - u) + .11 * u + .045 * Math.sin(Math.PI * u);
    const ridge = .5 + .5 * Math.cos(5 * a);
    add(-.05 - .09 * u + side * span * (.78 + .22 * Math.cos(a)), .10 + .42 * u + .025 * Math.sin(a),
      .12 + .13 * Math.sin(Math.PI * u) * Math.cos(a), .65 + .8 * ridge);
  }
  for (let i = 0; i < 40; i++) {
    const u = (i + .5) / 40, a = i * golden;
    add(-.19 + .075 * (1 - u) * Math.cos(a), .80 + .15 * u,
      .10 + .06 * (1 - u) * Math.sin(a), .8 * (1 - u) + .22);
  }
  for (let i = 0; i < 100; i++) {
    const a = 2 * Math.PI * random(i * 3 + 30000), r = Math.sqrt(random(i * 3 + 30001));
    add(.79 * r * Math.cos(a), r * Math.sin(a), .03, .9);
  }
  return targets.sort((a, b) => a.y - b.y);
}

function idleMaskPhase(seconds) {
  const smooth = t => t * t * (3 - 2 * t);
  if (seconds <= 0 || seconds >= 14) return 0;
  if (seconds < 4) return smooth(seconds / 4);
  if (seconds <= 10) return 1;
  return smooth((14 - seconds) / 4);
}

// The approved head: a simple volume with subtle facial geometry.
function facePoints(count, masks) {
  return Array.from({ length: count }, (_, i) => {
    const y = 2 * (i + .5) / count - 1;
    const phase = i * Math.PI * (3 - Math.sqrt(5));
    const radial = Math.sqrt(1 - y * y);
    const x = radial * Math.cos(phase) * .73 * (1 - .28 * Math.max(0, y));
    let z = radial * Math.sin(phase);
    const front = z > 0;
    const eye = front ? Math.exp(-((Math.abs(x) - .27) ** 2 / .009 + (y + .17) ** 2 / .008)) : 0;
    const nose = Math.exp(-(x ** 2 / .012 + (y - .02) ** 2 / .065));
    const mouth = front ? Math.exp(-(x ** 2 / .050 + (y - .37) ** 2 / .0018)) : 0;
    if (front) z += .25 * nose - .19 * eye - .09 * mouth;
    // hash01, not the golden ratio: phase already turns by it, and a seed on the
    // same ratio follows the angle, which weighted one side of the head and
    // tore its arrival in two.
    const seed = hash01(i);
    // On white paper a hollow is ink. These once lightened toward the ground, as
    // they had on black, and left the head without eyes or mouth.
    // Every face point has one stable destination in the signal aperture.
    const ring = .64 + .18 * (seed - .5);
    return { x, y, z: z * .65, seed, phase, mask: masks[i], shade: .6 + 1.1 * eye + .9 * mouth,
      sx: ring * Math.cos(phase), sy: ring * Math.sin(phase), sz: .08 * (seed - .5) };
  });
}

// One persistent point field; both renderers use the same geometry and motion.
function particleRenderer(canvas) {
  const count = 3800;
  const masks = maskTargets();
  const points = facePoints(count, masks);
  const gpuCanvas = canvas.cloneNode(false);
  let gpu = webgl(gpuCanvas, points);
  const ctx = canvas.getContext("2d", { alpha: false });
  if (gpu) canvas.replaceWith(gpuCanvas);
  let width = 1, height = 1, pixel = 1;
  let last = null;
  function active() { return gpu ? gpuCanvas : canvas; }
  function resize() {
    const box = active().getBoundingClientRect();
    pixel = Math.min(devicePixelRatio || 1, 2);
    width = Math.max(1, Math.round(box.width * pixel));
    height = Math.max(1, Math.round(box.height * pixel));
    if (active().width !== width) active().width = width;
    if (active().height !== height) active().height = height;
    if (last) draw(last);
  }
  function draw(state) {
    last = state;
    const scale = Math.min(width * .46, height * .45);
    if (gpu) {
      gpu.draw(width, height, pixel, scale, state);
      return;
    }
    if (!ctx) return;
    ctx.fillStyle = "#FFFFFF";
    ctx.fillRect(0, 0, width, height);
    const signal = state.signal || 0;
    const mask = state.mask || 0;
    const c = Math.cos(state.turn), s = Math.sin(state.turn);
    const cp = Math.cos(state.pitch || 0), sp = Math.sin(state.pitch || 0);
    for (const p of points) {
      // Eyes and mouth find their places first; the rest gathers around them.
      const drift = (1 - state.settle) * (.3 + p.seed * .75) * (1.25 - .5 * p.shade);
      let x = ((p.x * (1 - mask) + p.mask.x * mask) * (1 - signal) + p.sx * signal) * state.breath + drift * Math.cos(p.phase + state.t * .2);
      let y = ((p.y * (1 - mask) + p.mask.y * mask) * (1 - signal) + p.sy * signal) * state.breath + drift * Math.sin(p.phase + state.t * .2);
      let z = (p.z * (1 - mask) + p.mask.z * mask) * (1 - signal) + p.sz * signal;
      // A travelling compression field, shared by neighbours rather than per-point jitter.
      const wave = state.ripple * Math.sin(4 * x + 6 * y + 2 * z - 1.7 * state.t);
      x += .5 * wave;
      y += .8 * wave;
      z += .3 * wave;
      const yawDepth = z * c - x * s;
      const depth = yawDepth * cp - y * sp;
      y = y * cp + yawDepth * sp;
      const perspective = 1 / (1 - depth * .25);
      const light = Math.max(.025, Math.min(.95, (.12 + .79 * (depth + .65) / 1.3) * ((p.shade * (1 - mask) + p.mask.shade * mask) * (1 - signal) + signal)));
      // Stable, hard-edged stipple marks on the physical pixel grid.
      const dot = Math.max(1, Math.floor(pixel * (.65 + p.seed) * (1 + (.4 * mask + .7 * (p.shade - .6) * (1 - mask)) * (1 - signal)) + .5));
      ctx.fillStyle = "rgba(0,0,0," + light.toFixed(3) + ")";
      ctx.fillRect(Math.floor(width / 2 + (x * c + z * s) * perspective * scale - dot / 2),
        Math.floor(height / 2 + y * perspective * scale - dot / 2), dot, dot);
    }
  }
  const observer = new ResizeObserver(() => requestAnimationFrame(resize));
  observer.observe(active());
  gpuCanvas.addEventListener("webglcontextlost", event => {
    event.preventDefault();
    observer.disconnect();
    gpu = null;
    gpuCanvas.replaceWith(canvas);
    observer.observe(canvas);
    resize();
  });
  resize();
  return { draw, resize, mode: () => gpu ? "webgl" : "canvas2d" };
}

function webgl(canvas, points) {
  const gl = canvas.getContext("webgl", { alpha: false, antialias: false, depth: false });
  if (!gl) return null;
  const vertex = `
    attribute vec3 position;
    attribute vec3 detail;
    attribute vec3 aperture;
    attribute vec4 alternate;
    uniform float mask;
    uniform float signal;
    uniform vec2 resolution;
    uniform vec4 motion;
    uniform float pitch;
    uniform vec3 scale;
    varying float light;
    void main() {
      float t = motion.x, settle = motion.y, turn = motion.z, breath = motion.w;
      float drift = (1.0 - settle) * (0.3 + detail.x * 0.75) * (1.25 - 0.5 * detail.z);
      vec3 form = mix(mix(position, alternate.xyz, mask), aperture, signal);
      float x = form.x * breath + drift * cos(detail.y + t * 0.2);
      float y = form.y * breath + drift * sin(detail.y + t * 0.2);
      float z = form.z;
      float wave = scale.z * sin(4.0 * x + 6.0 * y + 2.0 * z - 1.7 * t);
      x += 0.5 * wave;
      y += 0.8 * wave;
      z += 0.3 * wave;
      float c = cos(turn), s = sin(turn);
      float yawDepth = z * c - x * s;
      float depth = yawDepth * cos(pitch) - y * sin(pitch);
      y = y * cos(pitch) + yawDepth * sin(pitch);
      float perspective = 1.0 / (1.0 - depth * 0.25);
      vec2 p = vec2(x * c + z * s, y) * perspective * scale.x;
      float dotSize = max(1.0, floor(scale.y * (0.65 + detail.x) * (1.0 + (0.4 * mask + 0.7 * (detail.z - 0.6) * (1.0 - mask)) * (1.0 - signal)) + 0.5));
      vec2 center = floor(resolution * 0.5 + p - dotSize * 0.5) + dotSize * 0.5;
      gl_Position = vec4(2.0 * center.x / resolution.x - 1.0, 1.0 - 2.0 * center.y / resolution.y, 0.0, 1.0);
      gl_PointSize = dotSize;
      light = clamp((0.12 + 0.79 * (depth + 0.65) / 1.3) * mix(mix(detail.z, alternate.w, mask), 1.0, signal), 0.025, 0.95);
    }`;
  const fragment = `
    precision mediump float;
    varying float light;
    void main() { gl_FragColor = vec4(vec3(0.0), light); }`;
  function shader(type, source) {
    const s = gl.createShader(type);
    gl.shaderSource(s, source);
    gl.compileShader(s);
    if (!gl.getShaderParameter(s, gl.COMPILE_STATUS)) throw new Error(gl.getShaderInfoLog(s));
    return s;
  }
  try {
    const program = gl.createProgram();
    gl.attachShader(program, shader(gl.VERTEX_SHADER, vertex));
    gl.attachShader(program, shader(gl.FRAGMENT_SHADER, fragment));
    gl.linkProgram(program);
    if (!gl.getProgramParameter(program, gl.LINK_STATUS)) throw new Error(gl.getProgramInfoLog(program));
    gl.useProgram(program);
    const data = new Float32Array(points.flatMap(p => [p.x, p.y, p.z, p.seed, p.phase, p.shade, p.sx, p.sy, p.sz, p.mask.x, p.mask.y, p.mask.z, p.mask.shade]));
    gl.bindBuffer(gl.ARRAY_BUFFER, gl.createBuffer());
    gl.bufferData(gl.ARRAY_BUFFER, data, gl.STATIC_DRAW);
    for (const [name, size, offset] of [["position", 3, 0], ["detail", 3, 12], ["aperture", 3, 24], ["alternate", 4, 36]]) {
      const location = gl.getAttribLocation(program, name);
      gl.enableVertexAttribArray(location);
      gl.vertexAttribPointer(location, size, gl.FLOAT, false, 52, offset);
    }
    const uniforms = Object.fromEntries(["resolution", "motion", "scale", "signal", "mask", "pitch"].map(name => [name, gl.getUniformLocation(program, name)]));
    gl.enable(gl.BLEND);
    gl.blendFunc(gl.SRC_ALPHA, gl.ONE_MINUS_SRC_ALPHA);
    gl.clearColor(1, 1, 1, 1);
    return { draw(width, height, pixel, scale, state) {
      gl.viewport(0, 0, width, height);
      gl.clear(gl.COLOR_BUFFER_BIT);
      gl.uniform2f(uniforms.resolution, width, height);
      gl.uniform4f(uniforms.motion, state.t, state.settle, state.turn, state.breath);
      gl.uniform3f(uniforms.scale, scale, pixel, state.ripple);
      gl.uniform1f(uniforms.pitch, state.pitch || 0);
      gl.uniform1f(uniforms.signal, state.signal || 0);
      gl.uniform1f(uniforms.mask, state.mask || 0);
      gl.drawArrays(gl.POINTS, 0, points.length);
    } };
  } catch (error) {
    console.warn("MASTER WebGL unavailable:", error.message);
    return null;
  }
}
