import assert from "node:assert/strict"
import { readFile } from "node:fs/promises"
import { test } from "node:test"

const source = await readFile(new URL("../brgen/app/javascript/controllers/share_controller.js", import.meta.url), "utf8")
const { default: Share } = await import("data:text/javascript;base64," + Buffer.from(source.replace(/^import .*$/m, "class Controller {}")).toString("base64"))

test("repeated copies restore the original label and disconnect cancels feedback", async (t) => {
  const writes = []
  const timers = new Map()
  let nextTimer = 0
  t.mock.method(globalThis, "setTimeout", callback => {
    const id = ++nextTimer
    timers.set(id, callback)
    return id
  })
  t.mock.method(globalThis, "clearTimeout", id => timers.delete(id))
  const descriptor = Object.getOwnPropertyDescriptor(globalThis, "navigator")
  Object.defineProperty(globalThis, "navigator", { configurable: true, value: { clipboard: { writeText: async text => writes.push(text) } } })
  t.after(() => {
    if (descriptor) Object.defineProperty(globalThis, "navigator", descriptor)
    else delete globalThis.navigator
  })

  const controller = new Share()
  controller.hasLabelTarget = true
  controller.labelTarget = { textContent: "Share" }
  controller.copiedValue = "Copied"
  controller.urlValue = "https://example.test/track"
  await controller.copy()
  assert.equal(controller.labelTarget.textContent, "Copied")
  await controller.copy()
  assert.deepEqual(writes, [controller.urlValue, controller.urlValue])
  assert.equal(timers.size, 1)
  timers.values().next().value()
  assert.equal(controller.labelTarget.textContent, "Share")
  assert.equal(timers.size, 0)

  await controller.copy()
  controller.disconnect()
  assert.equal(controller.labelTarget.textContent, "Share")
  assert.equal(timers.size, 0)

  let finishWrite
  navigator.clipboard.writeText = () => new Promise(resolve => { finishWrite = resolve })
  const pending = controller.copy()
  controller.disconnect()
  finishWrite()
  await pending
  assert.equal(controller.labelTarget.textContent, "Share")
  assert.equal(timers.size, 0)
})
