import assert from "node:assert/strict"
import { readFile } from "node:fs/promises"
import { test } from "node:test"

const source = await readFile(new URL("../brgen/app/javascript/controllers/form_submit_controller.js", import.meta.url), "utf8")
const standIn = source.replace(/^import .*stimulus.*$/m, "class Controller {}")
const { default: FormSubmit } = await import("data:text/javascript;base64," + Buffer.from(standIn).toString("base64"))

function element(tag = "div") {
  return {
    tag,
    className: "",
    textContent: "",
    dataset: {},
    children: [],
    appendChild(child) { this.children.push(child) },
    replaceChildren(child) { this.children = [child] },
    prepend(child) { this.children.unshift(child) }
  }
}

globalThis.document = {
  createElement: element,
  addEventListener() {},
  removeEventListener() {}
}

function field(value) {
  return {
    value,
    classes: new Set(),
    validity: "",
    listeners: {},
    classList: {
      add(name) { this.owner.classes.add(name) },
      remove(name) { this.owner.classes.delete(name) }
    },
    setCustomValidity(message) { this.validity = message },
    addEventListener(type, fn) { this.listeners[type] = fn }
  }
}

function form({ title = "Hello", content = "Body" } = {}) {
  const titleField = field(title)
  const contentField = field(content)
  titleField.classList.owner = titleField
  contentField.classList.owner = contentField
  contentField.hasAttribute = () => false

  const button = {
    disabled: false,
    attrs: {},
    setAttribute(name, value) { this.attrs[name] = value },
    removeAttribute(name) { delete this.attrs[name] }
  }

  const wrap = element()
  const root = {
    dataset: {},
    listeners: {},
    children: [],
    addEventListener(type, fn) { this.listeners[type] = fn },
    removeEventListener() {},
    prepend(child) { this.children.unshift(child) },
    querySelector(selector) {
      if (selector === '[name$="[title]"]') return titleField
      if (selector === '[name$="[content]"]') return contentField
      if (selector === "[data-form-submit-target='errors']") return wrap
      return null
    },
    querySelectorAll(selector) {
      if (selector.includes('button[type="submit"]')) return [button]
      if (selector === "input, textarea, select") return [titleField, contentField]
      return []
    }
  }

  return { element: root, button, wrap, titleField, contentField }
}

globalThis.window = { addEventListener() {}, removeEventListener() {} }

function controller(options) {
  const page = form(options)
  const c = new FormSubmit()
  c.element = page.element
  c.connect()
  return { c, ...page }
}

function event() {
  return { defaultPrevented: false, preventDefault() { this.defaultPrevented = true } }
}

const tick = () => new Promise((resolve) => setTimeout(resolve, 0))

test("connect restores a button left disabled by the browser cache", () => {
  const page = form()
  page.button.disabled = true
  const c = new FormSubmit()
  c.element = page.element
  c.connect()
  assert.equal(page.button.disabled, false)
})

test("lock disables the submit button on the next tick and marks it busy", async () => {
  const { c, button } = controller()
  c.lock()
  assert.equal(button.disabled, false, "the click is still dispatching in this tick")
  await tick()
  assert.equal(button.disabled, true)
  assert.equal(button.attrs["aria-busy"], "true")
})

test("unlock re-enables the button and clears busy state", async () => {
  const { c, button } = controller()
  c.lock()
  await tick()
  c.unlock()
  assert.equal(button.disabled, false)
  assert.equal(button.attrs["aria-busy"], undefined)
})

test("a valid submit is left to Turbo and does not cancel the event", () => {
  const { c } = controller()
  const submit = event()
  c.submit(submit)
  assert.equal(submit.defaultPrevented, false)
})

test("a blank submit is cancelled and does not leave the button dead", () => {
  const { c, button, wrap, contentField } = controller({ title: "", content: "" })
  const submit = event()
  c.submit(submit)
  assert.equal(submit.defaultPrevented, true)
  assert.equal(button.disabled, false, "nothing was sent, so the guard releases")
  assert.equal(contentField.validity, "Write something first.")
  assert.equal(wrap.children.length, 1, "the inline error list is rendered")
})

for (const order of [["lock", "submit"], ["submit", "lock"]]) {
  const dispatch = c => {
    const e = event()
    for (const method of order) c[method](e)
    return e.defaultPrevented
  }

  test(`${order.join(" then ")} permits one submit until completion`, async () => {
    const { c, button } = controller()
    assert.equal(dispatch(c), false)
    assert.equal(dispatch(c), true)
    assert.equal(button.disabled, false)
    await tick()
    assert.equal(button.disabled, true)
    assert.equal(dispatch(c), true)
    c.unlock()
    assert.equal(dispatch(c), false)
    c.unlock()
  })

  test(`${order.join(" then ")} allows correction after rejection`, async () => {
    const { c, button, contentField } = controller({ title: "", content: "" })
    assert.equal(dispatch(c), true)
    await tick()
    assert.equal(button.disabled, false)
    contentField.value = "Corrected"
    assert.equal(dispatch(c), false)
    c.unlock()
  })
}
