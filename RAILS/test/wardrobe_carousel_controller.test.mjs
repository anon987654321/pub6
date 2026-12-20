import assert from "node:assert/strict"
import { readFile } from "node:fs/promises"
import { test } from "node:test"

const path = "../amber/app/javascript/controllers/wardrobe_carousel_controller.js"
const source = await readFile(new URL(path, import.meta.url), "utf8")
const standalone = source.replace('import { Controller } from "@hotwired/stimulus"', "class Controller {}")
const { default: WardrobeCarousel } = await import(`data:text/javascript,${encodeURIComponent(standalone)}`)

function events() {
  const listeners = new Map()
  return {
    listeners,
    addEventListener: (type, handler) => listeners.set(type, handler),
    removeEventListener: (type, handler) => {
      if (listeners.get(type) === handler) listeners.delete(type)
    },
    emit: (type, event = {}) => listeners.get(type)?.(event)
  }
}

function mount(t, { focused = false } = {}) {
  const room = { ...events(), contains: target => target === "inside", querySelector: () => null }
  room.matches = selector => selector === ":focus-within" && focused
  const document = { ...events(), hidden: false }
  const motion = { ...events(), matches: false }
  const timers = new Set()
  globalThis.document = document
  globalThis.window = {
    matchMedia: () => motion,
    setTimeout: (_, delay) => {
      assert.ok(delay >= 4200, "keep the selected garment for a full interval")
      const handle = Symbol()
      timers.add(handle)
      return handle
    },
    clearTimeout: handle => timers.delete(handle)
  }
  const carousel = Object.assign(new WardrobeCarousel(), {
    element: room, zonesValue: { head: [{ id: 1 }, { id: 2 }] }, intervalValue: 4200
  })
  carousel.connect()
  t.after(() => {
    carousel.disconnect()
    delete globalThis.document
    delete globalThis.window
  })
  return { room, document, timers, carousel, motion }
}

test("autoplay stays stopped while focus moves within the room", t => {
  const { room, timers } = mount(t)
  assert.equal(timers.size, 1)
  room.emit("focusin")
  room.emit("focusout", { relatedTarget: "inside" })
  assert.equal(timers.size, 0)
  room.emit("focusout", { relatedTarget: "outside" })
  assert.equal(timers.size, 1)
})

test("leaving one pause condition does not cancel another", t => {
  const { room, document, timers } = mount(t, { focused: true })
  assert.equal(timers.size, 0)
  room.emit("pointerenter")
  room.emit("pointerleave")
  document.hidden = true
  document.emit("visibilitychange")
  document.hidden = false
  document.emit("visibilitychange")
  assert.equal(timers.size, 0)
  room.emit("pointerenter")
  room.emit("focusout", { relatedTarget: null })
  assert.equal(timers.size, 0)
  room.emit("pointerleave")
  assert.equal(timers.size, 1)
})

test("disconnect clears timer and listeners", t => {
  const { room, document, timers, carousel } = mount(t)
  carousel.disconnect()
  assert.equal(timers.size, 0)
  assert.equal(room.listeners.size, 0)
  assert.equal(document.listeners.size, 0)
})

test("changing motion preference respects focus and manual pause", t => {
  const { motion, room, timers, carousel } = mount(t)
  const reduce = value => { motion.matches = value; motion.emit("change") }
  reduce(true)
  assert.equal(timers.size, 0)
  room.emit("focusin")
  reduce(false)
  assert.equal(timers.size, 0)
  room.emit("focusout")
  assert.equal(timers.size, 1)
  carousel.toggle()
  reduce(true)
  reduce(false)
  assert.equal(timers.size, 0)
  carousel.disconnect()
  assert.equal(motion.listeners.size, 0)
})
