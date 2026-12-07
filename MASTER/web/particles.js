"use strict";

// One persistent point field; both renderers use the same geometry and motion.
function particleRenderer(canvas) {
  const count = 3800;
  const points = Array.from({ length: count }, (_, i) => {
    const y = 2 * (i + .5) / count - 1;
    const phase = i * Math.PI * (3 - Math.sqrt(5));
    const radial = Math.sqrt(1 - y * y);
    const x = radial * Math.cos(phase) * .73 * (1 - .28 * Math.max(0, y));
    let z = radial * Math.sin(phase);
    const front = z > 0;
    // Negative space is projected through the field: rear points must not
    // fill the eye sockets and mouth when viewed head-on.
    const eye = Math.exp(-((Math.abs(x) - .27) ** 2 / .023 + (y + .17) ** 2 / .017));
    const nose = Math.exp(-(x ** 2 / .009 + (y - .02) ** 2 / .065));
    const mouth = Math.exp(-(x ** 2 / .055 + (y - .37) ** 2 / .0035));
    if (front) z += .25 * nose - .19 * eye - .09 * mouth;
    const shade = (front ? .42 + 1.3 * Math.max(0, z) + .7 * nose : .08) * (1 - eye) ** 3 * (1 - mouth) ** 2;
    const seed = ((i * 2654435761) >>> 0) / 4294967296;
    // Every face point has one stable destination in the signal aperture.
    const ring = .64 + .18 * (seed - .5);
    return { x, y, z: z * .65, seed, phase, shade,
      sx: ring * Math.cos(phase), sy: ring * Math.sin(phase), sz: .08 * (seed - .5) };
  });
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
    active().width = width;
    active().height = height;
    if (last) draw(last);
  }
  function draw(state) {
    last = state;
    const scale = Math.min(width * .37, height * .43);
    if (gpu) {
      gpu.draw(width, height, pixel, scale, state);
      return;
    }
    if (!ctx) return;
    ctx.fillStyle = "#080808";
    ctx.fillRect(0, 0, width, height);
    const signal = state.signal || 0;
    const c = Math.cos(state.turn), s = Math.sin(state.turn);
    for (const p of points) {
      const drift = (1 - state.settle) * (.3 + p.seed * .75);
      const x = (p.x * (1 - signal) + p.sx * signal) * state.breath + drift * Math.cos(p.phase + state.t * .2);
      const y = (p.y * (1 - signal) + p.sy * signal) * state.breath + drift * Math.sin(p.phase + state.t * .2);
      const z = p.z * (1 - signal) + p.sz * signal + state.ripple * Math.sin(state.t * 1.5 + y * 7 + p.phase);
      const depth = z * c - x * s;
      const perspective = 1 / (1 - depth * .25);
      const light = Math.max(.025, Math.min(.95, (.12 + .79 * (depth + .65) / 1.3) * (p.shade * (1 - signal) + signal)));
      const dot = pixel * (1.4 + .55 * p.seed);
      ctx.fillStyle = "rgba(235,235,235," + light.toFixed(3) + ")";
      ctx.fillRect(width / 2 + (x * c + z * s) * perspective * scale, height / 2 + y * perspective * scale, dot, dot);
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

function webgl(canvas, points) {
  const gl = canvas.getContext("webgl", { alpha: false, antialias: false, depth: false });
  if (!gl) return null;
  const vertex = `
    attribute vec3 position;
    attribute vec3 detail;
    attribute vec3 aperture;
    uniform float signal;
    uniform vec2 resolution;
    uniform vec4 motion;
    uniform vec3 scale;
    varying float light;
    void main() {
      float t = motion.x, settle = motion.y, turn = motion.z, breath = motion.w;
      float drift = (1.0 - settle) * (0.3 + detail.x * 0.75);
      vec3 form = mix(position, aperture, signal);
      float x = form.x * breath + drift * cos(detail.y + t * 0.2);
      float y = form.y * breath + drift * sin(detail.y + t * 0.2);
      float z = form.z + scale.z * sin(t * 1.5 + y * 7.0 + detail.y);
      float c = cos(turn), s = sin(turn);
      float depth = z * c - x * s;
      float perspective = 1.0 / (1.0 - depth * 0.25);
      vec2 p = vec2(x * c + z * s, -y) * perspective * scale.x;
      gl_Position = vec4(2.0 * p / resolution, 0.0, 1.0);
      gl_PointSize = scale.y * (1.4 + 0.55 * detail.x);
      light = clamp((0.12 + 0.79 * (depth + 0.65) / 1.3) * mix(detail.z, 1.0, signal), 0.025, 0.95);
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
    const data = new Float32Array(points.flatMap(p => [p.x, p.y, p.z, p.seed, p.phase, p.shade, p.sx, p.sy, p.sz]));
    gl.bindBuffer(gl.ARRAY_BUFFER, gl.createBuffer());
    gl.bufferData(gl.ARRAY_BUFFER, data, gl.STATIC_DRAW);
    for (const [name, offset] of [["position", 0], ["detail", 12], ["aperture", 24]]) {
      const location = gl.getAttribLocation(program, name);
      gl.enableVertexAttribArray(location);
      gl.vertexAttribPointer(location, 3, gl.FLOAT, false, 36, offset);
    }
    const uniforms = Object.fromEntries(["resolution", "motion", "scale", "signal"].map(name => [name, gl.getUniformLocation(program, name)]));
    gl.enable(gl.BLEND);
    gl.blendFunc(gl.SRC_ALPHA, gl.ONE_MINUS_SRC_ALPHA);
    gl.clearColor(8 / 255, 8 / 255, 8 / 255, 1);
    return { draw(width, height, pixel, scale, state) {
      gl.viewport(0, 0, width, height);
      gl.clear(gl.COLOR_BUFFER_BIT);
      gl.uniform2f(uniforms.resolution, width, height);
      gl.uniform4f(uniforms.motion, state.t, state.settle, state.turn, state.breath);
      gl.uniform3f(uniforms.scale, scale, pixel, state.ripple);
      gl.uniform1f(uniforms.signal, state.signal || 0);
      gl.drawArrays(gl.POINTS, 0, points.length);
    } };
  } catch (error) {
    console.warn("MASTER WebGL unavailable:", error.message);
    return null;
  }
}
