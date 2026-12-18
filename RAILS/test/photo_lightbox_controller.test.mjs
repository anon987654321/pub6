import assert from "node:assert/strict"
import { readFile } from "node:fs/promises"
import { test } from "node:test"

const calls = { built: [], refreshed: 0, destroyed: 0 }
globalThis.lightGalleryStub = (element, options) => {
  calls.built.push({ element, options })
  return {
    refresh() { calls.refreshed += 1 },
    destroy() { calls.destroyed += 1 }
  }
}

const source = await readFile(new URL("../__shared/frontend/photo_lightbox_controller.js", import.meta.url), "utf8")
const standIn = source
  .replace(/^import .*stimulus.*$/m, "class Controller {}")
  .replace(/^import .*lightgallery.*$/m, "const lightGallery = globalThis.lightGalleryStub")
const { default: PhotoLightbox } = await import("data:text/javascript;base64," + Buffer.from(standIn).toString("base64"))

function harness() {
  calls.built.length = 0
  calls.refreshed = 0
  calls.destroyed = 0

  const listeners = new Map()
  const element = {
    addEventListener(name, fn) { listeners.set(name, fn) },
    removeEventListener(name) { listeners.delete(name) }
  }
  const controller = new PhotoLightbox()
  controller.element = element
  controller.connect()
  return { controller, element, listeners }
}

test("the gallery is built over the picker's thumbnails", () => {
  const { element } = harness()

  assert.equal(calls.built.length, 1)
  assert.equal(calls.built[0].element, element)
  assert.equal(calls.built[0].options.selector, "img.media_picker_thumb")
})

test("a re-rendered picker refreshes the gallery rather than rebuilding it", () => {
  const { listeners } = harness()

  listeners.get("media-picker:preview")()

  assert.equal(calls.refreshed, 1, "the gallery kept the URLs the picker revoked")
  assert.equal(calls.built.length, 1)
})

test("disconnecting destroys the gallery and drops the listener", () => {
  const { controller, listeners } = harness()

  controller.disconnect()

  assert.equal(calls.destroyed, 1)
  assert.equal(listeners.has("media-picker:preview"), false)
})
