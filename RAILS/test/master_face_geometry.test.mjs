import test from "node:test"
import assert from "node:assert/strict"
import { readFileSync } from "node:fs"
import { dirname, join } from "node:path"
import { fileURLToPath } from "node:url"

// The approved head as numbers: evenly weighted, with eyes and a mouth on paper.
const root = join(dirname(fileURLToPath(import.meta.url)), "..")
const FACE = readFileSync(join(root, "master/particles.js"), "utf8")
const { facePoints, maskTargets } = new Function(`${FACE}; return { facePoints, maskTargets }`)()

const points = facePoints(3800, maskTargets())
const mean = values => values.reduce((sum, value) => sum + value, 0) / values.length
const ink = (x, y, r) => mean(points.filter(p => p.z > 0 && Math.hypot(p.x - x, p.y - y) < r).map(p => p.shade))

test("a particle's weight does not follow its angle", () => {
  assert.ok(FACE.includes("const seed = hash01(i)"))
  assert.ok(!FACE.includes("2654435761"), "the golden-ratio seed moves with the golden angle")
  const east = Math.abs(mean(points.map(p => p.seed * Math.cos(p.phase))))
  const north = Math.abs(mean(points.map(p => p.seed * Math.sin(p.phase))))
  assert.ok(east < .03 && north < .03, `${east} ${north}`)
})

test("eyes and mouth carry more ink than the skin around them", () => {
  const skin = Math.max(ink(-.3, .1, .08), ink(0, -.45, .08))
  for (const [name, x, y] of [["left eye", -.27, -.17], ["right eye", .27, -.17], ["mouth", 0, .37]]) {
    assert.ok(ink(x, y, .05) > 1.4 * skin, name)
  }
})

test("every point is finite, inside the frame and inked", () => {
  for (const p of points) {
    assert.ok([p.x, p.y, p.z, p.shade].every(Number.isFinite))
    assert.ok(Math.abs(p.x) < 1 && Math.abs(p.y) <= 1 && p.shade > 0)
  }
})
