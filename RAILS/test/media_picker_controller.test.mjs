import assert from "node:assert/strict"
import { readFile } from "node:fs/promises"
import { test } from "node:test"

const source = await readFile(new URL("../__shared/frontend/media_picker_controller.js", import.meta.url), "utf8")
const standIn = source
  .replace(/^import .*stimulus.*$/m, "class Controller {}")
  .replace(/^import .*image_compression.*$/m, "const { compressImage, MAX_EDGE, QUALITY } = globalThis.pickerCompression")
const pending = []
globalThis.pickerCompression = {
  MAX_EDGE: 1600,
  QUALITY: 0.85,
  compressImage: (file) => new Promise(resolve => pending.push({ file, resolve }))
}
const { default: Picker } = await import("data:text/javascript;base64," + Buffer.from(standIn).toString("base64"))

globalThis.DataTransfer = class {
  files = []
  items = { add: file => this.files.push(file) }
}

function element() {
  return {
    children: [], dataset: {}, handlers: {}, classList: { remove() {} },
    append(...children) { this.children.push(...children) },
    appendChild(child) { this.children.push(child) },
    set innerHTML(_) { this.children = [] },
    addEventListener(name, fn) { this.handlers[name] = fn },
    dispatchEvent(event) { this.announced = event.type },
    setAttribute() {}, toggleAttribute() {}
  }
}
globalThis.document = { createElement: element }

function photo(name) { return new File(["photo"], name, { type: "image/jpeg" }) }
function picker(files = []) {
  pending.length = 0
  const c = new Picker()
  const attributes = new Set()
  c.element = {
    setAttribute: name => attributes.add(name),
    removeAttribute: name => attributes.delete(name),
    classList: { remove() {} }
  }
  c.inputTarget = { files, dispatchEvent: () => c.pick() }
  c.previewTarget = element()
  c.hasPreviewTarget = true
  c.connect()
  return { c, attributes }
}

test("a previous selection cannot overwrite a newer selection or clear its busy state", async () => {
  const a = photo("a.jpg"), b = photo("b.jpg")
  const { c, attributes } = picker([a])
  const first = c.pick()
  c.inputTarget.files = [b]
  const second = c.pick()
  pending[0].resolve(photo("a.webp"))
  await first
  assert.deepEqual(c.inputTarget.files, [b])
  assert.equal(attributes.has("aria-busy"), true)
  const compressed = photo("b.webp")
  pending[1].resolve(compressed)
  await second
  assert.deepEqual(c.inputTarget.files, [compressed])
  assert.equal(attributes.has("aria-busy"), false)
  c.disconnect()
})

test("removing the last photo revokes its preview and cannot resurrect it", async () => {
  const { c, attributes } = picker([photo("a.jpg")])
  const first = c.pick()
  assert.equal(c.objectUrls.length, 1)
  const remove = c.previewTarget.children[0].children[1].children.at(-1)
  remove.handlers.click()
  assert.equal(c.objectUrls.length, 0)
  assert.equal(attributes.has("aria-busy"), false)
  pending[0].resolve(photo("a.webp"))
  await first
  assert.deepEqual(c.inputTarget.files, [])
  c.disconnect()
})

test("reordering while compression runs preserves the new order", async () => {
  const a = photo("a.jpg"), b = photo("b.jpg")
  const { c } = picker([a, b])
  const first = c.pick()
  const move = c.previewTarget.children[0].children[1].children.at(-2)
  move.handlers.click()
  assert.deepEqual(c.inputTarget.files, [b, a])
  pending[0].resolve(photo("a-old.webp"))
  pending[1].resolve(photo("b-old.webp"))
  await first
  assert.deepEqual(c.inputTarget.files, [b, a])
  const bc = photo("b.webp"), ac = photo("a.webp")
  pending[2].resolve(bc)
  pending[3].resolve(ac)
  await new Promise(resolve => setImmediate(resolve))
  assert.deepEqual(c.inputTarget.files, [bc, ac])
  c.disconnect()
})

test("disconnect invalidates pending work and releases previews", async () => {
  const a = photo("a.jpg")
  const { c, attributes } = picker([a])
  const first = c.pick()
  c.disconnect()
  pending[0].resolve(photo("a.webp"))
  await first
  assert.deepEqual(c.inputTarget.files, [a])
  assert.equal(c.objectUrls.length, 0)
  assert.equal(attributes.has("aria-busy"), false)
})

test("a thumbnail reorder does not bubble into the external drop handler", async () => {
  const a = photo("a.jpg"), b = photo("b.jpg")
  const { c } = picker([a, b])
  c.compressed.add(a)
  c.compressed.add(b)
  await c.pick()
  const [first, second] = c.previewTarget.children
  first.handlers.dragstart()
  let stopped = false
  second.handlers.drop({ preventDefault() {}, stopPropagation() { stopped = true } })
  assert.equal(stopped, true)
  assert.deepEqual(c.inputTarget.files, [b, a])
  assert.equal(c.dragIndex, null)
  stopped = false
  second.handlers.drop({ preventDefault() {}, stopPropagation() { stopped = true } })
  assert.equal(stopped, false)
  c.disconnect()
})
