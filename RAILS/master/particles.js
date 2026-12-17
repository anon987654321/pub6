"use strict";

// A second destination for the same particles, inspired by the supplied mask.
// Two broad lobes, hollow eyes, a central ridge and an open oval mouth.
function maskTargets() {
  const targets = [];
  const golden = Math.PI * (3 - Math.sqrt(5));
  const random = i => {
    let n = Math.imul(i + 1, 0x45d9f3b);
    n = Math.imul(n ^ (n >>> 16), 0x45d9f3b);
    return ((n ^ (n >>> 16)) >>> 0) / 4294967296;
  };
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

// A sculpted head, not a displaced egg: a skull outline and a facial profile
// give the volume, small forms give the features, and every point keeps the
// surface normal that the light falls on. Y grows downwards, Z towards the viewer.
const HEAD_POINTS = 16000;
// Catmull-Rom through the knots, so no outline has a visible joint.
function ramp(knots, y) {
  let i = 1;
  while (i < knots.length - 1 && y > knots[i][0]) i++;
  const at = j => knots[Math.max(0, Math.min(knots.length - 1, j))];
  const [y0, a] = at(i - 1), [y1, b] = at(i), h = y1 - y0, t = Math.max(0, Math.min(1, (y - y0) / h));
  const slope = j => (at(j + 1)[1] - at(j - 1)[1]) / (at(j + 1)[0] - at(j - 1)[0] || 1) * h;
  return a + t * (slope(i - 1) + t * (3 * (b - a) - 2 * slope(i - 1) - slope(i) + t * (2 * (a - b) + slope(i - 1) + slope(i))));
}
// Half width, profile in front and depth behind, by height.
const HEAD_WIDTH = [[-.45, .60], [-.25, .61], [-.05, .595], [.15, .585], [.38, .54], [.58, .455], [.74, .355], [.86, .295], [1, .285], [1.25, .33], [1.45, .46]];
const HEAD_FRONT = [[-.45, .645], [-.25, .645], [-.06, .60], [.2, .60], [.42, .605], [.62, .575], [.76, .50], [.87, .28], [1, .14], [1.25, .13], [1.45, .17]];
const HEAD_BACK = [[-.45, .78], [-.2, .79], [.1, .70], [.4, .50], [.7, .38], [1, .36], [1.45, .40]];
const bump = (x, y, cx, cy, rx, ry) => Math.exp(-(((x - cx) / rx) ** 2 + ((y - cy) / ry) ** 2));
const EYE_X = .225, EYE_Y = -.085, MOUTH_Y = .475;
function headSurface(y, angle) {
  const s = Math.sin(angle), c = Math.cos(angle);
  // The skull closes as one dome above the brow.
  const dome = y < -.45 ? Math.sqrt(Math.max(0, 1 - ((y + .45) / .53) ** 2)) : 1;
  let x = dome * ramp(HEAD_WIDTH, y) * Math.sign(s) * Math.abs(s) ** .88;
  let z = dome * (c > 0 ? ramp(HEAD_FRONT, y) * c ** .78 : ramp(HEAD_BACK, y) * c);
  if (c > 0) {
    const a = Math.abs(x);
    const bridge = Math.max(0, Math.min(1, (y + .16) / .40));
    // The bridge rises out of the brow; started at one height it left a lit seam.
    const root = Math.max(0, Math.min(1, (y + .30) / .20));
    const nose = y > -.30 && y < .30 ? root * root * (3 - 2 * root) * (.05 + .16 * bridge ** 1.3) * Math.exp(-((x / (.045 + .045 * bridge)) ** 2)) * Math.min(1, (.30 - y) / .07) : 0;
    z += nose + .05 * bump(a, y, .085, .225, .045, .05);
    z += .036 * bump(a, y, .21, -.225, .17, .065);
    z -= .105 * bump(a, y, EYE_X, EYE_Y, .135, .085);
    z += .055 * bump(a, y, .36, .13, .13, .12);
    z -= .055 * bump(a, y, .33, .40, .11, .15);
    z -= .022 * bump(x, y, 0, .365, .035, .055);
    z += .062 * bump(x, y, 0, MOUTH_Y - .045, .15, .032) + .070 * bump(x, y, 0, MOUTH_Y + .055, .125, .038);
    z -= .050 * bump(x, y, 0, MOUTH_Y, .17, .014);
    z -= .045 * bump(x, y, 0, .60, .14, .035);
    z += .060 * bump(x, y, 0, .74, .15, .075);
  }
  return [x, y, z];
}
function headPoints(count) {
  const points = [], cross = (a, b) => [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]];
  const eyes = 760, ears = 620;
  // Dart throwing: marks keep their distance without forming rows, and sit
  // closer together where a face is read. Seeded, so every visit is the same.
  let seed = 20261217;
  const random = () => { seed = Math.imul(seed ^ (seed >>> 15), 0x2c1b3c6d) + 0x6d2b79f5 | 0; let n = Math.imul(seed ^ (seed >>> 13), 0x297a2d39); return ((n ^ (n >>> 16)) >>> 0) / 4294967296; };
  const cell = .03, grid = new Map(), key = (x, y, z) => ((x / cell + 64 | 0) * 16384 + (y / cell + 64 | 0)) * 256 + (z / cell + 64 | 0);
  const crowded = (p, gap) => {
    for (let a = -1; a < 2; a++) for (let b = -1; b < 2; b++) for (let d = -1; d < 2; d++)
      for (const q of grid.get(key(p[0] + a * cell, p[1] + b * cell, p[2] + d * cell)) || [])
        if ((q[0] - p[0]) ** 2 + (q[1] - p[1]) ** 2 + (q[2] - p[2]) ** 2 < gap * gap) return true;
    return false;
  };
  for (let i = 0; points.length < count - eyes - ears && i < 300000; i++) {
    const y = -.975 + 2.38 * random(), angle = Math.PI * (2 * random() - 1);
    const h = .004, p = headSurface(y, angle), py = headSurface(y + h, angle), pa = headSurface(y, angle + h);
    const n = cross([py[0] - p[0], py[1] - p[1], py[2] - p[2]], [pa[0] - p[0], pa[1] - p[1], pa[2] - p[2]]);
    const area = Math.hypot(...n) / (h * h);
    if (!(area > 0)) continue;
    const front = p[2] > .1, a = Math.abs(p[0]);
    const detail = front ? 1 + 1.6 * bump(a, y, EYE_X, EYE_Y, .16, .11) + 1.5 * bump(p[0], y, 0, MOUTH_Y, .19, .11) + .9 * bump(p[0], y, 0, .12, .13, .22) : .8;
    if (crowded(p, .0174 / Math.sqrt(detail))) continue;
    if (front && bump(a, y, EYE_X, EYE_Y, .098, .046) > .42) continue;
    const bucket = key(...p); grid.has(bucket) ? grid.get(bucket).push(p) : grid.set(bucket, [p]);
    const l = Math.hypot(...n), flip = n[0] * p[0] + n[2] * p[2] < 0 ? -1 : 1;
    // The jaw swings from below the ears; only the lips actually part.
    const lips = Math.exp(-((p[0] / .15) ** 4)), edge = .30 - .27 * lips;
    const jaw = front || y < .9 ? Math.max(0, Math.min(1, (y - MOUTH_Y + .02 * (1 - lips)) / edge)) * Math.max(0, Math.min(1, (1 - y) / .2)) * Math.max(0, Math.min(1, (p[2] + .25) / .5)) : 0;
    points.push({ x: p[0], y, z: p[2], nx: flip * n[0] / l, ny: flip * n[1] / l, nz: flip * n[2] / l, jaw, lips: front ? lips * bump(0, y, 0, MOUTH_Y + .012, 1, .03) : 0,
      upper: front ? bump(p[0], y, 0, MOUTH_Y - .04, .15, .03) : 0, neck: Math.max(0, Math.min(1, (y - .92) / .48)), brow: front ? bump(a, y, .21, -.24, .18, .075) : 0, eye: 0, u: 0, v: 0 });
  }
  // Ears between brow and nose: a shell standing off the skull, with a lit helix
  // round a darker bowl.
  for (let i = 0; i < ears; i++) {
    const side = i % 2 ? 1 : -1, k = (i >> 1) + .5, r = Math.sqrt(k / (ears / 2)), a = k * Math.PI * (3 - Math.sqrt(5));
    const u = r * Math.cos(a), w = r * Math.sin(a), rim = Math.max(0, Math.min(1, (r - .55) / .35));
    const y = .03 + .175 * w, taper = 1 - .30 * Math.max(0, w);
    points.push({ x: side * (ramp(HEAD_WIDTH, y) - .012 + .060 * (.5 - .5 * u) * taper + .016 * rim), y, z: -.02 + .095 * u * taper,
      nx: side * (.30 + .35 * rim), ny: .45 * w * rim - .1, nz: .30 + .45 * rim, jaw: 0, lips: 0, upper: 0, neck: 0, brow: 0, ear: side, eye: 0, u: 0, v: 0 });
  }
  for (let i = 0; i < eyes; i++) {
    const side = i % 2 ? 1 : -1, k = (i >> 1) + .5, r = Math.sqrt(k / (eyes / 2)), a = k * Math.PI * (3 - Math.sqrt(5));
    const u = r * Math.cos(a), w = r * Math.sin(a), v = w * Math.sqrt(Math.max(0, 1 - .55 * u * u));
    points.push({ x: side * EYE_X + .096 * u, y: EYE_Y + .045 * v, z: .555 + .035 * (1 - r * r) - .05 * Math.abs(u) ** 2,
      nx: .45 * u, ny: .35 * v, nz: .86, jaw: 0, lips: 0, upper: 0, neck: 0, brow: 0, eye: side, u, v });
  }
  return points;
}

// One pose for both renderers: x, y, size and light for every mark.
function poseHead(points, state, out) {
  const signal = state.signal || 0, mask = state.mask || 0, sweep = ((state.t * .55) % 1) * 3.2 - 1.6, open = state.open || 0, blink = state.blink || 0, listen = state.listen || 0;
  const c = Math.cos(state.turn), s = Math.sin(state.turn), cp = Math.cos(state.pitch || 0), sp = Math.sin(state.pitch || 0);
  const ex = (state.eyeX || 0) * .34, ey = (state.eyeY || 0) * .30, lid = 1 - blink;
  // The upper lid rests over the iris and lifts a little for a voice it hears.
  const lash = .98 - (1.50 + .14 * listen) * lid;
  const face = 1 - mask;
  let n = 0;
  for (const p of points) {
    const still = 1 - p.neck;
    let x = p.x, y = p.y + p.jaw * open * .10 - p.upper * open * .018 - p.brow * listen * .035, z = p.z - p.jaw * open * .035;
    let light;
    const rise = 1 + (state.breath - 1) * (1 + 2.2 * p.neck);
    x = (x * face + p.mask.x * mask) * rise;
    y = (y * face + p.mask.y * mask) * (1 + (state.breath - 1) * .5) - (state.breath - 1) * 1.1 * face;
    z = z * face + p.mask.z * mask;
    const drift = (1 - state.settle) * (.3 + p.seed * .75);
    x += drift * Math.cos(p.phase + state.t * .2); y += drift * Math.sin(p.phase + state.t * .2);
    const wave = state.ripple * Math.sin(4 * x + 6 * y + 2 * z - 1.7 * state.t);
    x += .4 * wave; y += .6 * wave; z += .4 * wave;
    // The neck stays with the body while the head turns on it.
    const follow = .35 + .65 * still;
    const tc = 1 + (c - 1) * follow, ts = s * follow, tp = sp * follow, tq = 1 + (cp - 1) * follow;
    const depth0 = z * tc - x * ts, px = x * tc + z * ts, depth = depth0 * tq - y * tp, py = y * tq + depth0 * tp;
    const a = p.nz * tc - p.nx * ts, nx = p.nx * tc + p.nz * ts, nz = a * tq - p.ny * tp, ny = p.ny * tq + a * tp;
    const facing = Math.max(0, Math.min(1, (nz + .04) / .22));
    // Key from above left, a thin rim from behind right, hardly any fill.
    const lit = Math.max(0, -.56 * nx - .50 * ny + .66 * nz);
    const rim = Math.max(0, .9 * nx - .1 * ny) ** 3 * (1 - Math.max(0, nz)) ** 1.4;
    let skin = (.035 + .92 * lit ** 1.7 + .75 * rim) * facing * (1 - .9 * p.neck) ;
    // Nothing hides marks behind others, so the far ear goes dark as she turns.
    if (p.ear) skin *= Math.max(0, Math.min(1, (.17 - p.ear * ts) / .10));
    if (p.eye) {
      const closed = p.v < lash;
      const dx = p.u - ex, dy = (p.v - ey) * .62, r = Math.hypot(dx, dy);
      const glint = Math.hypot(dx + .13, dy + .11) < .085;
      skin = closed ? (lash - p.v < .17 ? .02 : .06 + .34 * lit ** 1.5) * facing : (glint ? 1.2 : r < .21 ? 0 : r < .50 ? .42 + .9 * (r - .21) : .17 + .22 * (1 - Math.abs(p.u))) * facing;
      if (!closed && p.v < lash + .16) skin *= .5;
    }
    const gap = 1 - .95 * p.lips * Math.min(1, open * 2.5);
    // Waiting passes a band of light over the face; the head itself stays.
    const pass = signal * .55 * Math.exp(-(((p.y - sweep) / .16) ** 2)) * facing;
    light = (skin * gap + pass) * face + p.mask.shade * (.10 + .34 * (depth + .65)) * mask;
    const k = 1 / (1 - depth * .24);
    out[n++] = px * k; out[n++] = (py - .16 * face) * k;
    out[n++] = (p.eye ? .95 : .62 + .5 * p.seed + .62 * Math.min(1, light)) * k;
    out[n++] = Math.max(0, Math.min(1, light));
  }
}

// One persistent field of marks. The pose is computed once, and WebGL or
// Canvas2D only paints it, so both show the same face.
function particleRenderer(canvas) {
  const masks = maskTargets();
  const points = headPoints(HEAD_POINTS);
  points.forEach((p, i) => {
    p.seed = ((i * 2654435761) >>> 0) / 4294967296;
    p.phase = i * Math.PI * (3 - Math.sqrt(5));
    p.mask = masks[i % masks.length];
  });
  const marks = new Float32Array(points.length * 4);
  const gpuCanvas = canvas.cloneNode(false);
  let gpu = webgl(gpuCanvas, marks);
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
    active().width = width;
    active().height = height;
    if (last) draw(last);
  }
  function draw(state) {
    last = state;
    const scale = Math.min(width * .62, height * .395);
    // Marks grow with the face, so a large one stays solid and a small one open.
    const size = Math.max(pixel * .7, scale / 190);
    poseHead(points, state, marks);
    if (gpu) { gpu.draw(width, height, scale, size); return; }
    if (!ctx) return;
    ctx.fillStyle = "#080808";
    ctx.fillRect(0, 0, width, height);
    for (let i = 0; i < marks.length; i += 4) {
      if (marks[i + 3] < .02) continue;
      // Stable, hard-edged stipple marks on the physical pixel grid.
      // Whole-pixel marks round their size, so their light carries the difference.
      const exact = marks[i + 2] * size * 1.25, dot = Math.max(1, Math.floor(exact + .5));
      ctx.fillStyle = "rgba(235,235,235," + Math.min(1, marks[i + 3] * (exact / dot) ** 2).toFixed(3) + ")";
      ctx.fillRect(Math.floor(width / 2 + marks[i] * scale - dot / 2), Math.floor(height / 2 + marks[i + 1] * scale - dot / 2), dot, dot);
    }
  }
  const observer = new ResizeObserver(resize);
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

function webgl(canvas, marks) {
  const gl = canvas.getContext("webgl", { alpha: false, antialias: false, depth: false });
  if (!gl) return null;
  const vertex = `
    attribute vec4 mark;
    uniform vec2 resolution;
    uniform vec2 scale;
    varying float light;
    void main() {
      float exact = mark.z * scale.y * 1.25, dotSize = max(1.0, floor(exact + 0.5));
      vec2 center = floor(resolution * 0.5 + mark.xy * scale.x - dotSize * 0.5) + dotSize * 0.5;
      gl_Position = mark.w < 0.02 ? vec4(2.0, 2.0, 0.0, 1.0) :
        vec4(2.0 * center.x / resolution.x - 1.0, 1.0 - 2.0 * center.y / resolution.y, 0.0, 1.0);
      gl_PointSize = dotSize;
      light = min(1.0, mark.w * exact * exact / (dotSize * dotSize));
    }`;
  const fragment = `
    precision mediump float;
    varying float light;
    void main() { gl_FragColor = vec4(vec3(235.0 / 255.0), light); }`;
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
    gl.bindBuffer(gl.ARRAY_BUFFER, gl.createBuffer());
    gl.bufferData(gl.ARRAY_BUFFER, marks.byteLength, gl.DYNAMIC_DRAW);
    const location = gl.getAttribLocation(program, "mark");
    gl.enableVertexAttribArray(location);
    gl.vertexAttribPointer(location, 4, gl.FLOAT, false, 0, 0);
    const resolution = gl.getUniformLocation(program, "resolution"), scaling = gl.getUniformLocation(program, "scale");
    gl.enable(gl.BLEND);
    gl.blendFunc(gl.SRC_ALPHA, gl.ONE_MINUS_SRC_ALPHA);
    gl.clearColor(8 / 255, 8 / 255, 8 / 255, 1);
    return { draw(width, height, scale, size) {
      gl.viewport(0, 0, width, height);
      gl.clear(gl.COLOR_BUFFER_BIT);
      gl.uniform2f(resolution, width, height);
      gl.uniform2f(scaling, scale, size);
      gl.bufferSubData(gl.ARRAY_BUFFER, 0, marks);
      gl.drawArrays(gl.POINTS, 0, marks.length / 4);
    } };
  } catch (error) {
    console.warn("MASTER WebGL unavailable:", error.message);
    return null;
  }
}
