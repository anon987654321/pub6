import assert from "node:assert/strict"
import { mkdtemp, readFile, writeFile } from "node:fs/promises"
import { tmpdir } from "node:os"
import { join } from "node:path"
import { test } from "node:test"
import { pathToFileURL } from "node:url"

// The sheet-settle physics in its published shape. spring_physics.js is
// deliberately import-free, so it runs here without a browser; only the file
// must be copied to .mjs because the engine's package.json keeps .js CommonJS
// for Rails. What is exercised is the contract bottom_sheet_controller.js
// relies on: the M3 Expressive numbers, a settle that lands on its target
// with bounded overshoot, velocity inheritance that closes early, retargets
// that adopt position and velocity exactly, and the release decision that
// keeps the 80px thresholds.

const physicsPath = "../__shared/frontend/spring_physics.js"
const source = await readFile(new URL(physicsPath, import.meta.url), "utf8")
const dir = await mkdtemp(join(tmpdir(), "spring-physics-"))
const file = join(dir, "spring_physics.mjs")
await writeFile(file, source)
const {
  EXPRESSIVE_SPRING,
  prefersReducedMotion,
  releaseLevel,
  sampledVelocity,
  seededSamples,
  springMotion,
} = await import(pathToFileURL(file).href)

test("the spring is the Material 3 Expressive default spatial token set", () => {
  assert.deepEqual(EXPRESSIVE_SPRING, { mass: 1, stiffness: 380, dampingRatio: 0.8 })
})

test("a full-height settle lands on target with bounded overshoot", () => {
  const motion = springMotion({ from: 100, to: 0 })
  assert.ok(motion.durationMs >= 300 && motion.durationMs <= 600, `duration ${motion.durationMs}`)
  assert.ok(Math.abs(motion.offsetAt(motion.durationMs)) < 0.5, `end ${motion.offsetAt(motion.durationMs)}`)
  let min = Infinity
  for (let t = 0; t <= motion.durationMs; t += 1) min = Math.min(min, motion.offsetAt(t))
  // The expressive spring overshoots ~1.5 percent points past the target and
  // no further; a larger undershoot would push the sheet above the viewport.
  assert.ok(min > -2 && min < 0, `overshoot ${min.toFixed(2)}`)
  const frames = motion.keyframes()
  assert.ok(Math.abs(frames[0] - 100) < 1e-9, `first frame ${frames[0]}`)
  assert.equal(frames[frames.length - 1], 0)
  assert.ok(frames.length >= 20, `frame count ${frames.length}`)
})

test("an inherited fling reaches the target sooner than a release from rest", () => {
  const rest = springMotion({ from: 100, to: 0 })
  const fling = springMotion({ from: 100, to: 0, velocity: -150 })
  assert.ok(fling.offsetAt(60) < rest.offsetAt(60),
    `fling ${fling.offsetAt(60).toFixed(1)} vs rest ${rest.offsetAt(60).toFixed(1)}`)
  assert.ok(Math.abs(fling.offsetAt(fling.durationMs)) < 0.5)
})

test("a mid-flight retarget adopts the live position and velocity exactly", () => {
  const first = springMotion({ from: 100, to: 0 })
  const elapsed = 120
  const adoptedOffset = first.offsetAt(elapsed)
  const adoptedVelocity = first.velocityAt(elapsed)
  const second = springMotion({ from: adoptedOffset, to: 50, velocity: adoptedVelocity })
  assert.ok(Math.abs(second.offsetAt(0) - adoptedOffset) < 1e-9)
  assert.ok(Math.abs(second.velocityAt(0) - adoptedVelocity) < 1e-6)
  assert.ok(Math.abs(second.offsetAt(second.durationMs) - 50) < 0.5)
})

test("the velocity tracker reads the recent window and drops stale samples", () => {
  const samples = [
    { t: 0, x: 100 },   // stale: outside the window ending at 600
    { t: 500, x: 100 }, // stale: 100ms boundary
    { t: 560, x: 88 },
    { t: 600, x: 80 },
  ]
  assert.ok(Math.abs(sampledVelocity(samples, 600) - -200) < 1e-9)
  // Two events a few ms apart are pointer jitter, not motion.
  assert.equal(sampledVelocity([{ t: 600, x: 50 }, { t: 604, x: 48 }], 604), 0)
  assert.equal(sampledVelocity([], 600), 0)
})

test("seeded samples reproduce the adopted settle velocity", () => {
  const seeded = seededSamples(20, -400, 1000)
  assert.ok(Math.abs(sampledVelocity(seeded, 1000) - -400) < 1)
  // No motion adopted, no seed: a tap keeps the tracker quiet.
  assert.deepEqual(seededSamples(20, 0, 1000), [])
})

test("release keeps the 80px thresholds and adds a single fling step", () => {
  assert.equal(releaseLevel({ level: 1, delta: 0, velocity: 0 }), 1)
  assert.equal(releaseLevel({ level: 1, delta: 90, velocity: 0 }), 0)
  assert.equal(releaseLevel({ level: 1, delta: -90, velocity: 0 }), 2)
  // A fling commits the one step the drag distance was missing.
  assert.equal(releaseLevel({ level: 0, delta: 0, velocity: -150 }), 1)
  assert.equal(releaseLevel({ level: 2, delta: 0, velocity: 150 }), 1)
  // Never two steps, never past the ends, and distance wins over a fling.
  assert.equal(releaseLevel({ level: 0, delta: 0, velocity: -500 }), 1)
  assert.equal(releaseLevel({ level: 2, delta: -90, velocity: 0 }), 2)
  assert.equal(releaseLevel({ level: 0, delta: 90, velocity: 0 }), 0)
  assert.equal(releaseLevel({ level: 1, delta: 90, velocity: -150 }), 0)
})

test("the reduce guard reads matchMedia and survives its absence", () => {
  assert.equal(prefersReducedMotion({}), false)
  assert.equal(prefersReducedMotion({
    matchMedia: (query) => ({ matches: query.includes("reduce") }),
  }), true)
  assert.equal(prefersReducedMotion({
    matchMedia: () => ({ matches: false }),
  }), false)
})
