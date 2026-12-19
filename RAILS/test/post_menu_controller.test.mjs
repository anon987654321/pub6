import assert from "node:assert/strict"
import { readFile } from "node:fs/promises"
import { test } from "node:test"

const source = await readFile(new URL("../brgen/app/javascript/controllers/post_menu_controller.js", import.meta.url), "utf8")
const standIn = source.replace(/^import .*stimulus.*$/m, "class Controller {}")
const { default: PostMenu } = await import("data:text/javascript;base64," + Buffer.from(standIn).toString("base64"))

function classList(initial = []) {
  const names = new Set(initial)
  return {
    names,
    toggle(name, force) { force ? names.add(name) : names.delete(name) },
    contains(name) { return names.has(name) }
  }
}

function menu() {
  const item = { focused: 0, focus() { this.focused += 1 } }
  const button = {
    expanded: "false",
    focused: 0,
    getAttribute() { return this.expanded },
    setAttribute(name, value) { if (name === "aria-expanded") this.expanded = value },
    focus() { this.focused += 1 }
  }
  const list = { classList: classList(["hidden"]), querySelector: () => item }
  const c = new PostMenu()
  c.element = { contains: () => false }
  c.buttonTarget = button
  c.menuTarget = list
  return { c, button, list, item }
}

test("show expands the disclosure and focuses its first item", () => {
  const { c, button, list, item } = menu()
  c.show()
  assert.equal(button.expanded, "true")
  assert.equal(list.classList.contains("hidden"), false)
  assert.equal(item.focused, 1)
})

test("close restores focus to the trigger", () => {
  const { c, button, list } = menu()
  c.show()
  c.close()
  assert.equal(button.expanded, "false")
  assert.equal(list.classList.contains("hidden"), true)
  assert.equal(button.focused, 1)
})

test("a click outside closes without pulling focus back", () => {
  const { c, button, list } = menu()
  c.show()
  c.hide({ target: {} })
  assert.equal(list.classList.contains("hidden"), true)
  assert.equal(button.focused, 0)
})

test("Escape closes and returns focus", () => {
  const { c, button, list } = menu()
  c.show()
  const event = { key: "Escape", defaultPrevented: false, preventDefault() { this.defaultPrevented = true } }
  c.keydown(event)
  assert.equal(event.defaultPrevented, true)
  assert.equal(list.classList.contains("hidden"), true)
  assert.equal(button.focused, 1)
})

test("another key leaves the menu open", () => {
  const { c, button, list } = menu()
  c.show()
  c.keydown({ key: "Enter" })
  assert.equal(list.classList.contains("hidden"), false)
  assert.equal(button.focused, 0)
})
