// The picture on the front of Playlist: one sculpted throat in particles, kin to
// MASTER's face and Amber's mannequin. The marks keep their places on its
// surface; breath, ribs and sound pass through them, and a lamp deep inside
// lights what they lie on. Audio enters through update(audioData).
import { MODES, TAU, modeAfterStep } from "playlist_brgen_modes"

const GOLDEN = Math.PI * (3 - Math.sqrt(5))
const MARKS = 46000
const MARKS_SMALL = 20000
// Depth from the viewer to the far bend, in radii.
const NEAR = 0.62
const FAR = 11
const SLICES = 160
// Steps round one ring, where the five folds and the pen's shapes are worked out.
const RING = 120
// What was heard, newest first: born at the far end, with you a moment later.
const HISTORY = 64
const HEARD_EVERY = 0.05
const TRAVEL = 2.6
const DORMANT_AFTER_MS = 30000
// The lamp follows the music slowly, so no beat can flash the whole screen.
const LAMP_PER_FRAME = 0.012
const BUFFER_MAX = 1920

const clamp = (value, low = 0, high = 1) => Math.max(low, Math.min(high, value))
const level = value => clamp(Number(value) || 0)

// A sunflower on the screen, pulled towards the deep end where the form is read.
// Every mark is nudged about half a step off its place, so the eye finds a
// surface and never a row. Seeded: each visit meets the same throat.
function throatMarks(count) {
  let state = 20261217
  const random = () => {
    state = (state + 0x6d2b79f5) | 0
    let n = Math.imul(state ^ (state >>> 15), state | 1)
    n ^= n + Math.imul(n ^ (n >>> 7), n | 61)
    return ((n ^ (n >>> 14)) >>> 0) / 4294967296
  }
  const inner = 1 / FAR, width = 1 / NEAR - inner, pull = 0.64
  const marks = { count, angle: new Float32Array(count), cos: new Float32Array(count), sin: new Float32Array(count), z: new Float32Array(count), slice: new Float32Array(count), seed: new Float32Array(count) }
  for (let i = 0; i < count; i++) {
    const u = (i + 0.5) / count
    const radius = inner + width * u ** pull
    const step = Math.sqrt(2 * Math.PI * radius * width * pull * u ** (pull - 1) / count)
    const angle = i * GOLDEN + (random() - 0.5) * step / radius
    const z = clamp(1 / (radius + (random() - 0.5) * step), NEAR, FAR)
    marks.angle[i] = ((angle / TAU) % 1) * RING
    marks.cos[i] = Math.cos(angle)
    marks.sin[i] = Math.sin(angle)
    marks.z[i] = z
    marks.slice[i] = Math.min(SLICES - 1.001, sliceAt(z))
    marks.seed[i] = random()
  }
  return marks
}

// Slices sit evenly in log depth, so near and far ribs are drawn equally well.
const sliceAt = z => Math.log(z / NEAR) / Math.log(FAR / NEAR) * (SLICES - 1)
const depthAt = slice => NEAR * (FAR / NEAR) ** (slice / (SLICES - 1))

export class VisualEngine {
  constructor(canvas) {
    this.canvas = canvas
    this.mouse = { x: 0, y: 0, down: false, active: false }
    this.touch = { x: 0, y: 0, active: false }
    this.tilt = { x: 0, y: 0 }
    this.gaze = { x: 0, y: 0 }
    this.reducedMotion = window.matchMedia?.("(prefers-reduced-motion: reduce)")?.matches ?? false
    this.paused = false
    this.mode = 0
    this.time = 0
    this.flow = 0
    this.lamp = 0.55
    this.postureName = "awake"
    this.history = Array.from({ length: HISTORY }, () => ({ bass: 0, mid: 0, high: 0, beat: 0 }))
    this._sinceHeard = 0
    this._beatHeld = 0
    this._lastFrameAt = this._lastLoudAt = performance.now()
    this.slices = new Float32Array(SLICES * 6)
    this.walls = new Float32Array(SLICES * (RING + 1))
    this.marks = throatMarks(window.innerWidth < 768 ? MARKS_SMALL : MARKS)
    this.painted = new Float32Array(this.marks.count * 4)
    // pose() flips this whenever the painted buffer changes; a still engine
    // paints the flipped frame once and then rests in render().
    this.dirty = false

    const opts = { alpha: false, antialias: false, depth: false }
    this.gl = canvas.getContext("webgl", opts)
    if (this.gl) {
      this._onContextLost = () => this.#abandonGL()
      canvas.addEventListener("webglcontextlost", this._onContextLost)
      try {
        this.#initGL()
      } catch (err) {
        console.warn("playlist_brgen_visual: WebGL init failed, falling back to 2D", err)
        this.#abandonGL()
      }
    }
    if (!this.gl) this.ctx = this.canvas.getContext("2d")
    this.resize()
  }

  // A failed compile and a mid-session context loss land in the same place:
  // GL contexts are exclusive per element, so the 2D fallback needs a fresh
  // canvas. Swap in a clone and let the dirty flag repaint it through ctx.
  #abandonGL() {
    if (!this.gl) return
    const lost = this.canvas
    lost.removeEventListener("webglcontextlost", this._onContextLost)
    this.canvas = lost.cloneNode(false)
    lost.replaceWith(this.canvas)
    this.gl = null
    this.ctx = this.canvas.getContext("2d")
    this.resize()
  }

  #initGL() {
    const gl = this.gl
    const shader = (type, source) => {
      const s = gl.createShader(type)
      gl.shaderSource(s, source)
      gl.compileShader(s)
      if (!gl.getShaderParameter(s, gl.COMPILE_STATUS)) throw new Error(gl.getShaderInfoLog(s))
      return s
    }
    // The pose is worked out once, below; WebGL and 2D only paint it.
    this.prog = gl.createProgram()
    gl.attachShader(this.prog, shader(gl.VERTEX_SHADER, `
      attribute vec4 mark;
      uniform vec2 size;
      varying float light;
      void main() {
        gl_Position = vec4(mark.x / size.x * 2.0 - 1.0, 1.0 - mark.y / size.y * 2.0, 0.0, 1.0);
        gl_PointSize = mark.z;
        light = mark.w;
      }`))
    gl.attachShader(this.prog, shader(gl.FRAGMENT_SHADER, `
      precision mediump float;
      varying float light;
      void main() { gl_FragColor = vec4(vec3(0.95, 0.955, 0.95) * light, 1.0); }`))
    gl.linkProgram(this.prog)
    if (!gl.getProgramParameter(this.prog, gl.LINK_STATUS)) throw new Error(gl.getProgramInfoLog(this.prog))
    gl.useProgram(this.prog)
    this.buffer = gl.createBuffer()
    gl.bindBuffer(gl.ARRAY_BUFFER, this.buffer)
    const mark = gl.getAttribLocation(this.prog, "mark")
    gl.enableVertexAttribArray(mark)
    gl.vertexAttribPointer(mark, 4, gl.FLOAT, false, 0, 0)
    this.size = gl.getUniformLocation(this.prog, "size")
    // Marks overlap where the wall folds; the brighter one is the nearer one.
    gl.enable(gl.BLEND)
    gl.blendFunc(gl.ONE, gl.ONE_MINUS_SRC_COLOR)
    gl.clearColor(0, 0, 0, 1)
  }

  resize() {
    // The canvas fills the layout viewport, which window.innerWidth is not: they
    // differ by the browser chrome on a phone and by the scrollbar on a desktop.
    const rect = this.canvas.getBoundingClientRect()
    this.viewW = Math.max(1, Math.round(rect.width) || window.innerWidth)
    this.viewH = Math.max(1, Math.round(rect.height) || window.innerHeight)
    this.pixel = Math.min(window.devicePixelRatio || 1, 2, BUFFER_MAX / Math.max(this.viewW, this.viewH))
    this.w = this.canvas.width = Math.max(1, Math.round(this.viewW * this.pixel))
    this.h = this.canvas.height = Math.max(1, Math.round(this.viewH * this.pixel))
    this.gl?.viewport(0, 0, this.w, this.h)
    this.pose()
  }

  // With reduced motion the throat waits for music; whoever presses play has
  // asked for it, and the pause button is always there.
  get still() { return this.paused || (this.reducedMotion && !this.played) }

  update(audioData) {
    const now = performance.now()
    const seconds = clamp((now - this._lastFrameAt) / 1000, 0, 0.05)
    this._lastFrameAt = now
    const heard = { bass: level(audioData?.bass), mid: level(audioData?.mid), high: level(audioData?.high), beat: level(audioData?.beat) }
    const average = level(audioData?.average)
    // Playback in someone else's player is a fact, not a sound level: it keeps
    // the throat awake and breathing, and moves nothing that claims to be a beat.
    if (average > 0.02 || audioData?.externalPlaying === true) {
      this._lastLoudAt = now
      this.played = true
    }
    this.postureName = now - this._lastLoudAt > DORMANT_AFTER_MS ? "dormant" : "awake"
    if (this.still) return

    this.time += seconds
    const rest = this.postureName === "dormant" ? 0.35 : 1
    this.flow += seconds * rest * (this.mouse.down ? -1.1 : 1.1)
    this.lamp += clamp((this.postureName === "dormant" ? 0.4 : 0.55) + average * 0.6 - this.lamp, -LAMP_PER_FRAME, LAMP_PER_FRAME)

    this._beatHeld = Math.max(this._beatHeld, heard.beat)
    this._sinceHeard += seconds
    while (this._sinceHeard >= HEARD_EVERY) {
      this._sinceHeard -= HEARD_EVERY
      this.history.pop()
      this.history.unshift({ ...heard, beat: this._beatHeld })
      this._beatHeld = 0
    }

    const at = this.touch.active ? this.touch : this.mouse
    const look = this.touch.active || this.mouse.active
    const x = this.tilt.x * 4 + (look ? at.x / this.viewW - 0.5 : 0)
    const y = this.tilt.y * 4 + (look ? at.y / this.viewH - 0.5 : 0)
    this.gaze.x += (x - this.gaze.x) * 0.035
    this.gaze.y += (y - this.gaze.y) * 0.035
    this.pose()
  }

  // What the wall heard at this depth: 0 is this moment, at the far end.
  heardAt(depth) {
    const at = clamp((1 - depth) * TRAVEL / HEARD_EVERY + this._sinceHeard / HEARD_EVERY, 0, HISTORY - 1.001)
    const a = this.history[Math.floor(at)], b = this.history[Math.floor(at) + 1], f = at % 1
    const mix = key => a[key] + (b[key] - a[key]) * f
    return { bass: mix("bass"), mid: mix("mid"), high: mix("high"), beat: mix("beat") }
  }

  // One slice of the throat: its centre, its width, its light, and its wall.
  #slice(index) {
    const z = depthAt(index), depth = index / (SLICES - 1), t = this.time
    const heard = this.heardAt(depth)
    const bend = depth ** 1.6 * 1.55
    // Ribs stand closer together the deeper they are, and travel towards you.
    const ridge = (0.5 + 0.5 * Math.cos(13 * z ** 0.62 + this.flow * 1.9)) ** 2.2
    const breath = 0.03 * Math.sin(t * 0.8 - depth * 2)
    const radius = (1 - 0.34 * depth) * (1 + breath + 0.16 * heard.bass + 0.10 * heard.beat) * (1 - (0.10 + 0.12 * heard.mid) * ridge)
    const at = index * 6
    this.slices[at] = bend * (Math.sin(t * 0.11 + depth * 2.4) + 0.45 * Math.sin(t * 0.07 + 1.3)) - this.gaze.x * depth * 2.2
    this.slices[at + 1] = bend * 0.62 * (Math.cos(t * 0.09 + depth * 1.9) - 0.35) - this.gaze.y * depth * 1.6
    this.slices[at + 2] = z
    this.slices[at + 3] = heard.beat
    this.slices[at + 4] = ridge * heard.high

    // Five soft folds run the length of it, turning slowly like a shell.
    const shape = MODES[this.mode].shape, fold = 0.045 + 0.06 * heard.mid
    for (let j = 0; j <= RING; j++) {
      const angle = j / RING * TAU
      const pen = this.mode && j < RING ? shape(angle, (1 - depth) * 125, t, heard) / 75 * 0.55 : 0
      this.walls[index * (RING + 1) + j] = radius * (1 + fold * Math.cos(5 * angle + z * 0.55 + t * 0.05) + pen)
    }
    this.walls[index * (RING + 1) + RING] = this.walls[index * (RING + 1)]
  }

  pose() {
    const { slices, walls, painted, marks, pixel, lamp } = this
    for (let i = 0; i < SLICES; i++) this.#slice(i)
    const reach = Math.hypot(this.w, this.h) * 0.5, cx = this.w / 2, cy = this.h / 2
    const deep = Math.round(SLICES * 0.86) * 6, lampX = slices[deep], lampY = slices[deep + 1], lampZ = slices[deep + 2]
    for (let m = 0, n = 0; m < marks.count; m++) {
      const i = marks.slice[m] | 0, f = marks.slice[m] - i, a = i * 6, b = a + 6
      const j = Math.min(RING - 1, marks.angle[m] | 0), g = marks.angle[m] - j, w = i * (RING + 1) + j, v = w + RING + 1
      const cos = marks.cos[m], sin = marks.sin[m], z = marks.z[m], seed = marks.seed[m]
      const near = walls[w] + (walls[w + 1] - walls[w]) * g, next = walls[v] + (walls[v + 1] - walls[v]) * g
      const r = near + (next - near) * f
      const around = (walls[w + 1] - walls[w] + (walls[v + 1] - walls[v] - walls[w + 1] + walls[w]) * f) * RING / TAU
      const x = slices[a] + (slices[b] - slices[a]) * f + r * cos, y = slices[a + 1] + (slices[b + 1] - slices[a + 1]) * f + r * sin

      // The wall's own normal, pointing in at the air.
      const dz = slices[b + 2] - slices[a + 2], dr = (next - near) / dz
      const alongX = (slices[b] - slices[a]) / dz + dr * cos, alongY = (slices[b + 1] - slices[a + 1]) / dz + dr * sin
      const acrossX = around * cos - r * sin, acrossY = around * sin + r * cos
      let nx = -acrossY, ny = acrossX, nz = acrossY * alongX - acrossX * alongY
      const long = Math.sqrt(nx * nx + ny * ny + nz * nz) || 1
      nx /= long; ny /= long; nz /= long

      const facing = clamp((-(nx * x + ny * y + nz * z) / Math.sqrt(x * x + y * y + z * z) + 0.02) / 0.16)
      const lx = lampX - x, ly = lampY - y, lz = lampZ - z, far = Math.sqrt(lx * lx + ly * ly + lz * lz) || 1
      const lit = Math.max(0, (nx * lx + ny * ly + nz * lz) / far)
      // A little light from above left, so the near wall keeps its form too.
      const key = Math.max(0, 0.42 * nx + 0.62 * ny - 0.66 * nz)
      const fade = clamp((z - NEAR) / 0.5) * clamp((FAR - z) / 2.2)
      const beat = slices[a + 3] + (slices[b + 3] - slices[a + 3]) * f, edge = slices[a + 4] + (slices[b + 4] - slices[a + 4]) * f
      const light = clamp(fade * facing * (lamp * (0.16 + 3.8 * lit * Math.sqrt(lit) / (1 + 0.004 * far * far) + 1.3 * key * key) + 0.6 * beat * (0.25 + lit) + 0.8 * edge * seed))

      const size = light < 0.02 ? 0 : Math.max(1, Math.round(pixel * (0.5 + 0.6 * seed + 0.9 * light) * (0.8 + 0.55 / z)))
      const half = size % 2 ? 0.5 : 0
      painted[n++] = Math.floor(cx + x / z * reach) + half
      painted[n++] = Math.floor(cy + y / z * reach) + half
      painted[n++] = size
      painted[n++] = light
    }
    this.dirty = true
  }

  render() {
    const { gl, ctx, painted } = this
    // A still engine owns one true frame — reduced motion before the first
    // play, or a paused picture. Repainting it sixty times a second spends
    // battery redrawing the same dots, so paint the dirty pose and rest.
    if (!this.dirty && this.still) return
    this.dirty = false
    if (gl) {
      gl.clear(gl.COLOR_BUFFER_BIT)
      gl.uniform2f(this.size, this.w, this.h)
      gl.bufferData(gl.ARRAY_BUFFER, painted, gl.DYNAMIC_DRAW)
      gl.drawArrays(gl.POINTS, 0, this.marks.count)
      return
    }
    if (!ctx) return
    ctx.globalAlpha = 1
    ctx.fillStyle = "#000"
    ctx.fillRect(0, 0, this.w, this.h)
    ctx.fillStyle = "#f2f4f2"
    for (let i = 0; i < painted.length; i += 4) {
      const size = painted[i + 2]
      if (!size) continue
      ctx.globalAlpha = painted[i + 3]
      ctx.fillRect(Math.floor(painted[i] - size / 2), Math.floor(painted[i + 1] - size / 2), size, size)
    }
  }

  setTouch(x, y, active) {
    this.touch = { x: clamp(x, 0, this.viewW), y: clamp(y, 0, this.viewH), active }
  }

  setMouse(x, y, down, active) {
    this.mouse = { x: clamp(x, 0, this.viewW), y: clamp(y, 0, this.viewH), down, active }
  }

  // Step through MODES; returns the new mode.
  shiftMode(step) {
    this.mode = modeAfterStep(this.mode, step)
    this.pose()
    return this.mode
  }

  destroy() {
    if (this._onContextLost && this.canvas) this.canvas.removeEventListener("webglcontextlost", this._onContextLost)
    if (!this.gl) return
    this.gl.deleteBuffer(this.buffer)
    this.gl.deleteProgram(this.prog)
    this.gl = null
  }
}
