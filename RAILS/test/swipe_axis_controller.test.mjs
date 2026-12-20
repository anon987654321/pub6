import assert from "node:assert/strict"
import { mkdtemp, readFile, writeFile } from "node:fs/promises"
import { tmpdir } from "node:os"
import { join } from "node:path"
import { test } from "node:test"
import { pathToFileURL } from "node:url"

// brgen's dating swipe controller, run against a small fake DOM. Stimulus,
// haptics and the offline queue are stand-ins; the axis lock is the subject.

class ClassList {
  constructor() { this.set = new Set() }
  add(...names) { names.forEach((name) => this.set.add(name)) }
  remove(...names) { names.forEach((name) => this.set.delete(name)) }
  contains(name) { return this.set.has(name) }
}

class Card {
  constructor() {
    this.classList = new ClassList()
    this.style = {}
    this.dataset = { userId: "u1" }
  }

  remove() {}
}

const controllerPath = "../brgen/app/javascript/controllers/swipe_controller.js"
const source = await readFile(new URL(controllerPath, import.meta.url), "utf8")
const stubs = [
  "class Controller {}",
  "const enqueueSync = async () => {}",
  "const Haptics = { pulse: () => {} }",
].join("\n")
const dir = await mkdtemp(join(tmpdir(), "swipe-axis-"))
const file = join(dir, "swipe_controller.mjs")
await writeFile(file, stubs + "\n" + source.replace(/^import .*$/gm, ""))
const { default: Swipe } = await import(pathToFileURL(file).href)

function mount() {
  const controller = new Swipe()
  controller.element = new Card()
  controller.mode = "dating"
  controller.gallery = null
  controller.stack = null
  controller.currentCard = new Card()
  controller.cards = [controller.currentCard]
  controller.committing = false
  controller.threshold = 80
  controller.maxRotate = 18
  return controller
}

function gesture(x, y) {
  return { clientX: x, clientY: y, preventDefault() {}, target: { closest: () => null } }
}

test("a vertical drag returns the card to the page scroll", () => {
  const controller = mount()
  const card = controller.currentCard

  controller.pointerDown(gesture(100, 100))
  controller.pointerMove(gesture(104, 140))

  assert.equal(controller.axis, "vertical")
  assert.equal(controller.isDragging, false, "the card stops following a vertical thumb")
  assert.equal(controller.currentX, 0)
  assert.equal(card.classList.contains("dragging"), false)
  assert.equal(card.style.transform, "", "no horizontal transform survives an aborted drag")
})

test("a horizontal drag still moves the card", () => {
  const controller = mount()
  const card = controller.currentCard

  controller.pointerDown(gesture(100, 100))
  controller.pointerMove(gesture(150, 104))

  assert.equal(controller.axis, "horizontal")
  assert.equal(controller.isDragging, true)
  assert.match(card.style.transform, /translateX/)
})

test("small movement does not commit to an axis", () => {
  const controller = mount()

  controller.pointerDown(gesture(100, 100))
  controller.pointerMove(gesture(102, 102))

  assert.equal(controller.axis, null)
  assert.equal(controller.isDragging, true)
  assert.equal(controller.currentX, 0)
})

test("a nested carousel owns its drag even inside a dating card", () => {
  const c = mount()
  const nested = {}
  c.element.contains = node => node === nested
  const event = gesture(40, 10)
  event.target.closest = selector => selector.includes("carousel") ? nested : null
  c.pointerDown(event)
  assert.ok(!c.isDragging)
})
