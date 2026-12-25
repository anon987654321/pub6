import { test } from "node:test"
import assert from "node:assert/strict"
import { readFileSync, mkdtempSync, writeFileSync, rmSync } from "node:fs"
import { fileURLToPath, pathToFileURL } from "node:url"
import { dirname, join } from "node:path"
import { tmpdir } from "node:os"

const root = join(dirname(fileURLToPath(import.meta.url)), "..")
const app = join(root, "brgen/app/javascript")

// The visual imports its sibling through the Rails importmap's bare specifier;
// node wants a real relative path, so both modules are staged into a scratch
// directory with the import rewritten, and the engine then runs there for real.
const scratch = mkdtempSync(join(tmpdir(), "playlist-visual-"))
process.on("exit", () => { try { rmSync(scratch, { recursive: true, force: true }) } catch {} })
writeFileSync(join(scratch, "modes.mjs"), readFileSync(join(app, "playlist_brgen_modes.js"), "utf8"))
writeFileSync(
  join(scratch, "visual.mjs"),
  readFileSync(join(app, "playlist_brgen_visual.js"), "utf8")
    .replace('from "playlist_brgen_modes"', 'from "./modes.mjs"')
)
const { VisualEngine } = await import(pathToFileURL(join(scratch, "visual.mjs")).href)

// A stub WebGL context whose shader and program always compile: enough for
// #initGL() to succeed so the context-loss path can be exercised for real.
const glStub = new Proxy({}, {
  get: (_target, prop) => {
    if (prop === "getShaderParameter" || prop === "getProgramParameter") return () => true
    if (prop === "getAttribLocation") return () => 0
    return () => ({})
  }
})

// The paint counter lives on the context itself, because a context-lost swap
// replaces the whole canvas — and with it the harness's first ctx — while the
// engine keeps going on the clone's context. Reading engine.ctx.count is the
// only count that follows the engine.
function makeCanvas(withGL) {
  const listeners = new Map()
  let swapped = false
  const ctx = {
    fillStyle: "",
    globalAlpha: 1,
    count: 0,
    fillRect() { this.count += 1 },
    clearRect() {}
  }
  const canvas = {
    width: 0,
    height: 0,
    getContext(type) { return type === "webgl" ? (withGL ? glStub : null) : type === "2d" ? ctx : null },
    getBoundingClientRect() { return { width: 400, height: 300 } },
    addEventListener(type, fn) {
      if (!listeners.has(type)) listeners.set(type, [])
      listeners.get(type).push(fn)
    },
    removeEventListener(type, fn) {
      const held = listeners.get(type) || []
      const at = held.indexOf(fn)
      if (at >= 0) held.splice(at, 1)
    },
    cloneNode() { return makeCanvas(false).canvas },
    replaceWith() { swapped = true }
  }
  return { canvas, ctx, listeners, swapped: () => swapped }
}

function stage(withGL, reducedMotion) {
  const parts = makeCanvas(withGL)
  globalThis.window = {
    innerWidth: 400,
    devicePixelRatio: 1,
    matchMedia: () => ({ matches: reducedMotion })
  }
  return { engine: new VisualEngine(parts.canvas), ...parts }
}

const painted = engine => engine.ctx.count

test("a still engine paints once and then rests", () => {
  const s = stage(false, true)
  assert.ok(s.engine.reducedMotion, "the staged engine reads reduced motion")
  s.engine.render()
  const first = painted(s.engine)
  assert.ok(first > 0, "the first frame paints even under reduced motion")
  s.engine.render()
  assert.equal(painted(s.engine), first, "a still, clean engine does not repaint")
  s.engine.resize()
  s.engine.render()
  assert.ok(painted(s.engine) > first, "a resize dirties the pose and repaints once")
  const afterResize = painted(s.engine)
  s.engine.render()
  assert.equal(painted(s.engine), afterResize, "and rests again after that one frame")
})

test("pressing play wakes a reduced-motion engine", () => {
  const s = stage(false, true)
  s.engine.render()
  const quiet = painted(s.engine)
  s.engine.update({ average: 1, bass: 0.4, beat: 0.5 })
  s.engine.render()
  assert.ok(s.engine.played, "audio marks the engine as played")
  assert.ok(painted(s.engine) > quiet, "audio dirties the pose and the frame advances")
})

test("a paused engine rests; real unpausing repaints", () => {
  const s = stage(false, true)
  s.engine.render()
  const first = painted(s.engine)
  s.engine.paused = true
  s.engine.render()
  assert.equal(painted(s.engine), first, "paused means still: no repaint")
  s.engine.paused = false
  s.engine.update({ average: 1 })
  s.engine.render()
  assert.ok(painted(s.engine) > first, "the resumed engine advances and repaints")
})

test("a full-motion engine never rests: every render paints", () => {
  const s = stage(false, false)
  s.engine.render()
  const a = painted(s.engine)
  s.engine.render()
  assert.ok(painted(s.engine) > a, "the still gate must not bite without reduced motion or pause")
})

test("a lost GL context swaps in a fresh 2D canvas and keeps painting", () => {
  const s = stage(true, true)
  assert.ok(s.engine.gl, "the stub GL context inits")
  s.engine.render()
  const fired = s.listeners.get("webglcontextlost") || []
  assert.equal(fired.length, 1, "the context-loss listener is on the canvas")
  fired.forEach(fn => fn({}))
  assert.equal(s.engine.gl, null, "the GL context is abandoned")
  assert.ok(s.engine.ctx, "a 2D context is in its place")
  assert.ok(s.swapped(), "the dead canvas was replaced in the document")
  assert.notEqual(s.engine.canvas, s.canvas, "the engine now paints on the clone")
  s.engine.render()
  const afterLoss = painted(s.engine)
  assert.ok(afterLoss > 0, "the swap left a dirty pose, so the 2D path paints it")
  s.engine.render()
  assert.equal(painted(s.engine), afterLoss, "and the still gate applies to the 2D path too")
})

test("destroy on a 2D engine removes nothing that is not there and does not throw", () => {
  const s = stage(false, false)
  s.engine.destroy()
  assert.equal(s.engine.gl, null)
})

test("destroy after context loss does not throw on the swapped canvas", () => {
  const s = stage(true, false)
  ;(s.listeners.get("webglcontextlost") || []).forEach(fn => fn({}))
  s.engine.destroy()
  assert.equal(s.engine.gl, null)
})
