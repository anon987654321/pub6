import { test } from "node:test"
import assert from "node:assert/strict"
import { readFileSync } from "node:fs"
import { fileURLToPath } from "node:url"
import { dirname, join } from "node:path"

const root = join(dirname(fileURLToPath(import.meta.url)), "..")
const FACE = readFileSync(join(root, "master/particles.js"), "utf8")
const MANNEQUIN = readFileSync(join(root, "amber/app/javascript/controllers/mannequin_controller.js"), "utf8")

// The hash as the source states it, with semicolons and spacing removed, so the
// two copies are compared for what they compute rather than how they are typed.
function body(source) {
  const match = source.match(/function hash01\(i\) \{([\s\S]*?)\n\}/)
  assert.ok(match, "hash01 is defined")
  return match[1].replace(/;/g, "").replace(/\s+/g, "")
}

// The same mix, written once here: pinned values below are the contract.
function hash01(i) {
  let n = Math.imul(i + 1, 0x45d9f3b)
  n = Math.imul(n ^ (n >>> 16), 0x45d9f3b)
  return ((n ^ (n >>> 16)) >>> 0) / 4294967296
}

test("the face and the mannequin carry the same hash", () => {
  assert.equal(body(FACE), body(MANNEQUIN))
})

test("the hash is reproducible", () => {
  const pinned = [
    [0, 0.19197247340343893],
    [1, 0.40099445544183254],
    [2, 0.8738833826500922],
    [3, 0.8019889111164957],
    [42, 0.35938581451773643],
    [3799, 0.057436342583969235]
  ]

  for (const [index, value] of pinned) assert.equal(hash01(index), value)
})

test("the hash spreads across the unit interval", () => {
  const values = Array.from({ length: 1000 }, (_, i) => hash01(i))

  assert.ok(values.every(value => value >= 0 && value < 1))
  assert.ok(new Set(values).size > 990, "distinct seeds")
})

test("the mask keeps its historical call sites", () => {
  // PRESERVE_FIRST: the approved silhouette stays bit-identical because the
  // indices the mask passes are untouched. A change here changes the face.
  for (const call of ["random(i * 5)", "random(i * 5 + 1)", "random(i * 5 + 2)"]) {
    assert.ok(FACE.includes(call), call)
  }
  assert.ok(FACE.includes("const random = hash01"))
})

test("the mannequin seeds from the shared hash", () => {
  assert.ok(MANNEQUIN.includes("const seed = hash01(index)"))
  assert.ok(!MANNEQUIN.includes("2654435761"), "the old multiplier is gone")
})
