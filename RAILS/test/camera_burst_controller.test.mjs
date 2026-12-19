import assert from "node:assert/strict"
import { readFile } from "node:fs/promises"
import { test } from "node:test"

const source = await readFile(new URL("../__shared/frontend/camera_burst_controller.js", import.meta.url), "utf8")
const standIn = source.replace(/^import .*stimulus.*$/m, "class Controller {}")
const { default: Burst } = await import("data:text/javascript;base64," + Buffer.from(standIn).toString("base64"))

globalThis.DataTransfer = class {
  files = []
  items = { add: file => this.files.push(file) }
}

globalThis.document = {
  createElement: () => ({
    width: 0,
    height: 0,
    getContext: () => ({ drawImage() {} }),
    toBlob: (resolve) => resolve(new Blob([ "jpeg" ], { type: "image/jpeg" }))
  }),
  querySelector: () => null
}

function cameraStream() {
  const track = { stopped: false, stop() { this.stopped = true } }
  const stream = { tracks: [ track ], getTracks: () => [ track ] }
  globalThis.streams.push(stream)
  return stream
}

globalThis.streams = []

// Node's own navigator is a getter, so the camera API is installed over it.
function cameraAPI() {
  return {
    mediaDevices: {
      getUserMedia: async (constraints) => {
        globalThis.constraints = constraints
        return cameraStream()
      }
    }
  }
}
function setNavigator(value) {
  Object.defineProperty(globalThis, "navigator", { value, configurable: true, writable: true })
}
setNavigator(cameraAPI())

function burst({ frames = 3, interval = 0, videoWidth = 40, videoHeight = 30 } = {}) {
  globalThis.streams.length = 0
  const c = new Burst()
  const input = { files: [], dispatched: null, dispatchEvent(event) { this.dispatched = event.type } }
  c.element = { querySelector: () => input }
  c.dialogTarget = {
    open: false,
    showModal() { this.open = true },
    close() { this.open = false }
  }
  c.videoTarget = { srcObject: null, videoWidth, videoHeight, play: async () => {} }
  c.hasVideoTarget = true
  c.countTarget = { textContent: "" }
  c.hasCountTarget = true
  c.countLabelValue = "%{count} taken"
  c.framesValue = frames
  c.intervalValue = interval
  c.facingValue = "environment"
  c.inputValue = "#item_photos"
  c.connect()
  return { c, input }
}

test("one shutter press takes the whole burst into the gallery input", async () => {
  const { c, input } = burst({ frames: 3 })

  await c.burst()

  assert.equal(input.files.length, 3, "the burst did not arrive as a set")
  assert.equal(input.dispatched, "change", "the picker never rendered or compressed the set")
  assert.equal(c.countTarget.textContent, "3 taken")
  assert.equal(input.files.filter(file => file.type === "image/jpeg").length, 3)
})

test("a second shutter while the first runs does not interleave a second set", async () => {
  const { c, input } = burst({ frames: 3, interval: 5 })

  const first = c.burst()
  const second = c.burst()
  await Promise.all([ first, second ])

  assert.equal(input.files.length, 3)
  assert.equal(c.taken, 3)
})

test("the shutter asks for the rear camera and shows the preview", async () => {
  const { c } = burst()

  await c.open()

  assert.equal(globalThis.constraints.video.facingMode, "environment")
  assert.equal(globalThis.constraints.audio, false)
  assert.equal(c.dialogTarget.open, true)
  assert.equal(c.videoTarget.srcObject, globalThis.streams[0])
})

test("closing the overlay stops the camera", async () => {
  const { c } = burst()
  await c.open()

  c.close()
  c.closed()

  assert.equal(c.dialogTarget.open, false)
  assert.equal(globalThis.streams[0].tracks[0].stopped, true, "the camera stayed on after the overlay closed")
  assert.equal(c.videoTarget.srcObject, null)
})

test("a frame with no picture is not captured", async () => {
  const { c, input } = burst({ frames: 3, videoWidth: 0, videoHeight: 0 })

  await c.burst()

  assert.equal(input.files.length, 0)
  assert.equal(c.countTarget.textContent, "")
})

test("without a camera API the corner camera hands off to the file input", async () => {
  const { c, input } = burst()
  setNavigator({})
  let took = false
  c.application = { getControllerForElementAndIdentifier: () => ({ takePhoto: () => { took = true } }) }

  try {
    await c.open()
    assert.equal(took, true, "the button did nothing where no camera API exists")
    assert.equal(c.dialogTarget.open, false, "the overlay opened with no camera to show")
    assert.equal(input.files.length, 0)
  } finally {
    setNavigator(cameraAPI())
  }
})

// A modal dialog's backdrop is part of the dialog's own box, so a tap that
// lands outside its rectangle is a tap on the backdrop. People expect that tap
// to put the camera away, and nothing was listening for it.
function backdrop({ open = true } = {}) {
  const handlers = new Map()
  const dialog = {
    open,
    showModal() { this.open = true },
    close() { this.open = false },
    addEventListener(name, fn) { handlers.set(name, fn) },
    removeEventListener(name) { handlers.delete(name) },
    getBoundingClientRect: () => ({ left: 100, top: 100, right: 700, bottom: 900 })
  }
  const controller = new Burst()
  controller.element = { querySelector: () => null }
  controller.dialogTarget = dialog
  controller.hasVideoTarget = false
  controller.connect()
  return { controller, dialog, handlers }
}

const tap = (target, clientX, clientY) => ({ target, clientX, clientY, preventDefault() {} })

test("a tap on the backdrop puts the camera away", () => {
  const { dialog, handlers } = backdrop()

  handlers.get("click")(tap(dialog, 20, 20))

  assert.equal(dialog.open, false)
})

test("a tap inside the dialog leaves it open", () => {
  const { dialog, handlers } = backdrop()

  handlers.get("click")(tap(dialog, 400, 500))

  assert.equal(dialog.open, true, "a tap on the dialog's own padding is not a dismissal")
})

test("a tap on the shutter is not a dismissal", () => {
  const { dialog, handlers } = backdrop()

  handlers.get("click")(tap({ tagName: "BUTTON" }, 400, 500))

  assert.equal(dialog.open, true)
})

test("disconnecting drops the backdrop listener", () => {
  const { controller, handlers } = backdrop()

  controller.disconnect()

  assert.equal(handlers.has("click"), false)
})

test("permission denial falls back without opening the dialog", async () => {
  const { c } = burst()
  let fallback = 0
  c.application = { getControllerForElementAndIdentifier: () => ({ takePhoto: () => { fallback += 1 } }) }
  setNavigator({ mediaDevices: { getUserMedia: async () => { throw new Error("denied") } } })
  try {
    await c.open()
    assert.equal(fallback, 1)
    assert.equal(c.dialogTarget.open, false)
    assert.equal(c.opening, false)
  } finally {
    setNavigator(cameraAPI())
  }
})

test("duplicate open and disconnect during permission request release the late stream", async () => {
  const { c } = burst()
  let resolve
  let requests = 0
  setNavigator({ mediaDevices: { getUserMedia: () => {
    requests += 1
    return new Promise(done => { resolve = done })
  } } })
  try {
    const pending = c.open()
    await c.open()
    assert.equal(requests, 1)
    c.disconnect()
    const stream = cameraStream()
    resolve(stream)
    await pending
    assert.equal(stream.tracks[0].stopped, true)
    assert.equal(c.dialogTarget.open, false)
  } finally {
    setNavigator(cameraAPI())
  }
})

test("closing during a burst discards the cancelled set", async () => {
  const { c, input } = burst({ interval: 5 })
  await c.open()
  const pending = c.burst()
  c.close()
  await pending
  assert.equal(input.files.length, 0)
  assert.equal(c.shooting, false)
})
